import hashlib
import os
import sqlite3
from contextlib import asynccontextmanager, contextmanager
from typing import Optional

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

DB_PATH = os.getenv("DB_PATH", "users.db")


@contextmanager
def get_db():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    try:
        yield conn
        conn.commit()
    finally:
        conn.close()


def init_db():
    os.makedirs(os.path.dirname(DB_PATH) or ".", exist_ok=True)
    with get_db() as db:
        db.execute(
            """CREATE TABLE IF NOT EXISTS users (
                id            INTEGER PRIMARY KEY AUTOINCREMENT,
                name          TEXT NOT NULL,
                email         TEXT NOT NULL UNIQUE,
                password_hash TEXT NOT NULL,
                created_at    TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            )"""
        )


def hash_password(password: str) -> str:
    # Nunca guardamos la contraseña en texto plano, solo su hash SHA-256
    return hashlib.sha256(password.encode()).hexdigest()


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    print(f"Base de datos lista en {DB_PATH}")
    yield


app = FastAPI(title="Users API (Python + SQLite)", lifespan=lifespan)


class UserCreate(BaseModel):
    name: str
    email: str
    password: str


class UserUpdate(BaseModel):
    name: Optional[str] = None
    email: Optional[str] = None
    password: Optional[str] = None


COLUMNS = "id, name, email, created_at"  # nunca se devuelve el hash de la contraseña


@app.get("/health")
def health():
    return {"service": "users-api", "lang": "python", "db": DB_PATH, "status": "ok"}


@app.post("/users", status_code=201)
def create_user(user: UserCreate):
    with get_db() as db:
        try:
            cur = db.execute(
                "INSERT INTO users (name, email, password_hash) VALUES (?, ?, ?)",
                (user.name, user.email, hash_password(user.password)),
            )
        except sqlite3.IntegrityError:
            raise HTTPException(409, "El email ya está registrado")
        row = db.execute(f"SELECT {COLUMNS} FROM users WHERE id = ?", (cur.lastrowid,)).fetchone()
    return dict(row)


@app.get("/users")
def list_users():
    with get_db() as db:
        rows = db.execute(f"SELECT {COLUMNS} FROM users ORDER BY id").fetchall()
    return [dict(r) for r in rows]


@app.get("/users/{user_id}")
def get_user(user_id: int):
    with get_db() as db:
        row = db.execute(f"SELECT {COLUMNS} FROM users WHERE id = ?", (user_id,)).fetchone()
    if not row:
        raise HTTPException(404, "Usuario no encontrado")
    return dict(row)


@app.put("/users/{user_id}")
def update_user(user_id: int, data: UserUpdate):
    get_user(user_id)  # 404 si no existe
    fields, values = [], []
    if data.name is not None:
        fields.append("name = ?"); values.append(data.name)
    if data.email is not None:
        fields.append("email = ?"); values.append(data.email)
    if data.password is not None:
        fields.append("password_hash = ?"); values.append(hash_password(data.password))
    if not fields:
        raise HTTPException(400, "No se envió ningún campo para actualizar")
    with get_db() as db:
        try:
            db.execute(f"UPDATE users SET {', '.join(fields)} WHERE id = ?", (*values, user_id))
        except sqlite3.IntegrityError:
            raise HTTPException(409, "El email ya está registrado")
    return get_user(user_id)


@app.delete("/users/{user_id}")
def delete_user(user_id: int):
    get_user(user_id)
    with get_db() as db:
        db.execute("DELETE FROM users WHERE id = ?", (user_id,))
    return {"message": f"Usuario {user_id} eliminado"}
