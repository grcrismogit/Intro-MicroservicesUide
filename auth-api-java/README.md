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
