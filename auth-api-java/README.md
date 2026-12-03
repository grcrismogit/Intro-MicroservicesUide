# Auth API (Java + Spring Boot + SQLite)

**Hace una sola cosa:** autenticar (login).

## Contrato (lo único que ven los demás)

| Método | Ruta | Body | Respuesta |
|---|---|---|---|
| GET | `/health` | | estado |
| POST | `/login` | `{"username","password"}` | 200 `{"valid":true,"token":...}` o 401 `{"valid":false}` |
| POST | `/register` | `{"username","password"}` | 201 |
| GET | `/login-attempts` | | historial de intentos |

Usuario de prueba: **admin / admin123**.
Base de datos: `auth.db` (SQLite) con las tablas `credentials`, `sessions` y `login_attempts`.

## Construir y correr este servicio solo

```powershell
docker build -t auth-api .
docker run -d --name auth-api -p 8001:8001 -v auth_data:/data auth-api
docker logs auth-api
```

Sin Docker (con Java 21 y Maven): `mvn spring-boot:run`.

## Base de datos: SQLite o DynamoDB

La misma imagen sirve para los dos entornos. Se elige con `DB_ENGINE`:

```powershell
# Local (por defecto): SQLite en /data
docker run -d -p 8001:8001 -v datos:/data auth-api
# AWS: DynamoDB (en ECS las credenciales salen del rol IAM de la tarea)
docker run -d -p 8001:8001 -e DB_ENGINE=dynamodb -e DYNAMODB_TABLE=auth_table -e AWS_REGION=us-east-1 auth-api
```

Ver el README principal para la tabla de variables y el despliegue en ECS Fargate.
