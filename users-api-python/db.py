"""Capa de datos de la Users API.

Una sola API, dos motores. La variable de entorno DB_ENGINE decide cuál se usa:

    DB_ENGINE=sqlite    (por defecto)  -> archivo SQLite en DB_PATH (entorno local / Docker Compose)
    DB_ENGINE=dynamodb                 -> tabla DynamoDB en DYNAMODB_TABLE (entorno AWS / Fargate)

Los dos repositorios exponen los mismos métodos, así main.py no sabe (ni le importa)
dónde se guardan los datos.
"""
import os
import sqlite3
from contextlib import contextmanager
from datetime import datetime, timezone
from decimal import Decimal
from typing import Optional


class EmailAlreadyExists(Exception):
    pass


def now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S")


# ---------------------------------------------------------------------------
# SQLite (local)
# ---------------------------------------------------------------------------
class SqliteUserRepo:
    COLUMNS = "id, name, email, created_at"  # nunca se devuelve el hash de la contraseña

    def __init__(self, path: str):
        self.path = path
        self.description = f"sqlite:{path}"

    @contextmanager
    def _db(self):
        conn = sqlite3.connect(self.path)
        conn.row_factory = sqlite3.Row
        try:
            yield conn
            conn.commit()
        finally:
            conn.close()

    def init(self):
        os.makedirs(os.path.dirname(self.path) or ".", exist_ok=True)
        with self._db() as db:
            db.execute(
                """CREATE TABLE IF NOT EXISTS users (
                    id            INTEGER PRIMARY KEY AUTOINCREMENT,
                    name          TEXT NOT NULL,
                    email         TEXT NOT NULL UNIQUE,
                    password_hash TEXT NOT NULL,
                    created_at    TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
                )"""
            )

    def create(self, name: str, email: str, password_hash: str) -> dict:
        with self._db() as db:
            try:
                cur = db.execute(
                    "INSERT INTO users (name, email, password_hash) VALUES (?, ?, ?)",
                    (name, email, password_hash),
                )
            except sqlite3.IntegrityError:
                raise EmailAlreadyExists()
            new_id = cur.lastrowid
        return self.get(new_id)

    def list(self) -> list:
        with self._db() as db:
            rows = db.execute(f"SELECT {self.COLUMNS} FROM users ORDER BY id").fetchall()
        return [dict(r) for r in rows]

    def get(self, user_id: int) -> Optional[dict]:
        with self._db() as db:
            row = db.execute(f"SELECT {self.COLUMNS} FROM users WHERE id = ?", (user_id,)).fetchone()
        return dict(row) if row else None

    def update(self, user_id: int, fields: dict) -> Optional[dict]:
        sets = ", ".join(f"{k} = ?" for k in fields)
        with self._db() as db:
            try:
                db.execute(f"UPDATE users SET {sets} WHERE id = ?", (*fields.values(), user_id))
            except sqlite3.IntegrityError:
                raise EmailAlreadyExists()
        return self.get(user_id)

    def delete(self, user_id: int) -> bool:
        with self._db() as db:
            cur = db.execute("DELETE FROM users WHERE id = ?", (user_id,))
        return cur.rowcount > 0


# ---------------------------------------------------------------------------
# DynamoDB (AWS)
# ---------------------------------------------------------------------------
class DynamoUserRepo:
    """Tabla con clave de partición `id` (Number).

    DynamoDB no tiene AUTOINCREMENT, así que el ítem id=0 guarda un contador
    atómico (`seq`) que se incrementa en cada alta. Ese ítem se filtra en los listados.
    """

    COUNTER_ID = 0

    def __init__(self, table_name: str, region: Optional[str], endpoint: Optional[str]):
        import boto3  # solo se importa si se usa DynamoDB

        kwargs = {"region_name": region}
        if endpoint:  # opcional: DynamoDB Local para pruebas
            kwargs["endpoint_url"] = endpoint
        self.table = boto3.resource("dynamodb", **kwargs).Table(table_name)
        self.description = f"dynamodb:{table_name}"

    def init(self):
        # La tabla se crea con los scripts de aws/ (o docker-compose.dynamodb.yml).
        # Aquí solo comprobamos que existe para fallar pronto si falta o no hay permisos.
        self.table.load()

    @staticmethod
    def _public(item: dict) -> dict:
        return {
            "id": int(item["id"]),
            "name": item["name"],
            "email": item["email"],
            "created_at": item["created_at"],
        }

    def _scan_all(self) -> list:
        items, kwargs = [], {}
        while True:
            page = self.table.scan(**kwargs)
            items.extend(page.get("Items", []))
            if "LastEvaluatedKey" not in page:
                return [i for i in items if int(i["id"]) != self.COUNTER_ID]
            kwargs["ExclusiveStartKey"] = page["LastEvaluatedKey"]

    def _email_taken(self, email: str, exclude_id: Optional[int] = None) -> bool:
        return any(i["email"] == email and int(i["id"]) != exclude_id for i in self._scan_all())

    def _next_id(self) -> int:
        resp = self.table.update_item(
            Key={"id": self.COUNTER_ID},
            UpdateExpression="ADD seq :one",
            ExpressionAttributeValues={":one": 1},
            ReturnValues="UPDATED_NEW",
        )
        return int(resp["Attributes"]["seq"])

    def create(self, name: str, email: str, password_hash: str) -> dict:
        if self._email_taken(email):
            raise EmailAlreadyExists()
        item = {
            "id": self._next_id(),
            "name": name,
            "email": email,
            "password_hash": password_hash,
            "created_at": now_iso(),
        }
        self.table.put_item(Item=item)
        return self._public(item)

    def list(self) -> list:
        return sorted((self._public(i) for i in self._scan_all()), key=lambda u: u["id"])

    def get(self, user_id: int) -> Optional[dict]:
        if user_id == self.COUNTER_ID:
            return None
        item = self.table.get_item(Key={"id": Decimal(user_id)}).get("Item")
        return self._public(item) if item else None

    def update(self, user_id: int, fields: dict) -> Optional[dict]:
        if "email" in fields and self._email_taken(fields["email"], exclude_id=user_id):
            raise EmailAlreadyExists()
        names = {f"#{k}": k for k in fields}
        values = {f":{k}": v for k, v in fields.items()}
        self.table.update_item(
            Key={"id": Decimal(user_id)},
            UpdateExpression="SET " + ", ".join(f"#{k} = :{k}" for k in fields),
            ExpressionAttributeNames=names,
            ExpressionAttributeValues=values,
        )
        return self.get(user_id)

    def delete(self, user_id: int) -> bool:
        if user_id == self.COUNTER_ID:
            return False
        resp = self.table.delete_item(Key={"id": Decimal(user_id)}, ReturnValues="ALL_OLD")
        return "Attributes" in resp


# ---------------------------------------------------------------------------
def build_repo():
    engine = os.getenv("DB_ENGINE", "sqlite").lower()
    if engine == "dynamodb":
        return DynamoUserRepo(
            table_name=os.getenv("DYNAMODB_TABLE", "users_table"),
            region=os.getenv("AWS_REGION", "us-east-1"),
            endpoint=os.getenv("DYNAMODB_ENDPOINT") or None,
        )
    if engine == "sqlite":
        return SqliteUserRepo(os.getenv("DB_PATH", "users.db"))
    raise RuntimeError(f"DB_ENGINE no soportado: {engine} (usa sqlite o dynamodb)")
