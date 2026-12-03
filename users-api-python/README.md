# Users API (Python + FastAPI + SQLite)

**Hace una sola cosa:** gestionar usuarios.

## Contrato (lo único que ven los demás)

| Método | Ruta | Body |
|---|---|---|
| GET | `/health` | |
| POST | `/users` | `{"name","email","password"}` |
| GET | `/users` | |
| GET | `/users/{id}` | |
| PUT | `/users/{id}` | cualquiera de `name`, `email`, `password` |
| DELETE | `/users/{id}` | |

Base de datos: `users.db` (SQLite), en `/data` dentro del contenedor.

## Construir y correr este servicio solo

```powershell
docker build -t users-api .
docker run -d --name users-api -p 8000:8000 -v users_data:/data users-api
docker logs users-api
```

Sin Docker: `pip install -r requirements.txt` y `uvicorn main:app --port 8000`.

## Base de datos: SQLite o DynamoDB

La misma imagen sirve para los dos entornos. Se elige con `DB_ENGINE`:

```powershell
# Local (por defecto): SQLite en /data
docker run -d -p 8000:8000 -v datos:/data users-api
# AWS: DynamoDB (en ECS las credenciales salen del rol IAM de la tarea)
docker run -d -p 8000:8000 -e DB_ENGINE=dynamodb -e DYNAMODB_TABLE=users_table -e AWS_REGION=us-east-1 users-api
```

Ver el README principal para la tabla de variables y el despliegue en ECS Fargate.
