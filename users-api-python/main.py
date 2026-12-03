import hashlib
import os
from contextlib import asynccontextmanager
from typing import Optional

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

from db import EmailAlreadyExists, build_repo

# SQLite en local o DynamoDB en AWS, según DB_ENGINE (ver db.py)
repo = build_repo()


def hash_password(password: str) -> str:
    # Nunca guardamos la contraseña en texto plano, solo su hash SHA-256
    return hashlib.sha256(password.encode()).hexdigest()


@asynccontextmanager
async def lifespan(app: FastAPI):
    repo.init()
    print(f"Base de datos lista: {repo.description}", flush=True)
    yield


app = FastAPI(title="Users API (Python + SQLite/DynamoDB)", lifespan=lifespan)


class UserCreate(BaseModel):
    name: str
    email: str
    password: str


class UserUpdate(BaseModel):
    name: Optional[str] = None
    email: Optional[str] = None
    password: Optional[str] = None


@app.get("/health")
def health():
    return {
        "service": "users-api",
        "lang": "python",
        "engine": os.getenv("DB_ENGINE", "sqlite"),
        "db": repo.description,
        "status": "ok",
    }


@app.post("/users", status_code=201)
def create_user(user: UserCreate):
    try:
        return repo.create(user.name, user.email, hash_password(user.password))
    except EmailAlreadyExists:
        raise HTTPException(409, "El email ya está registrado")


@app.get("/users")
def list_users():
    return repo.list()


@app.get("/users/{user_id}")
def get_user(user_id: int):
    user = repo.get(user_id)
    if not user:
        raise HTTPException(404, "Usuario no encontrado")
    return user


@app.put("/users/{user_id}")
def update_user(user_id: int, data: UserUpdate):
    get_user(user_id)  # 404 si no existe
    fields = {}
    if data.name is not None:
        fields["name"] = data.name
    if data.email is not None:
        fields["email"] = data.email
    if data.password is not None:
        fields["password_hash"] = hash_password(data.password)
    if not fields:
        raise HTTPException(400, "No se envió ningún campo para actualizar")
    try:
        return repo.update(user_id, fields)
    except EmailAlreadyExists:
        raise HTTPException(409, "El email ya está registrado")


@app.delete("/users/{user_id}")
def delete_user(user_id: int):
    if not repo.delete(user_id):
        raise HTTPException(404, "Usuario no encontrado")
    return {"message": f"Usuario {user_id} eliminado"}
