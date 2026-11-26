# Microservicios multilenguaje con SQLite y Docker

Cuatro APIs REST independientes. Cada una tiene su propia base de datos SQLite, su Dockerfile y un volumen de Docker para que los datos no se pierdan.

| API | Lenguaje | Framework | Funcionalidad | Puerto | Base de datos | Volumen |
|---|---|---|---|---|---|---|
| Users API | Python 3.12 | FastAPI | CRUD de usuarios | 8000 | `users.db` | `users_data` |
| Auth API | Java 21 | Spring Boot | Login y validación de credenciales | 8001 | `auth.db` | `auth_data` |
| Orders API | Go 1.23 | net/http | CRUD de pedidos | 8002 | `orders.db` | `orders_data` |
| Products API | JavaScript (Node 20) | Express | CRUD de productos | 8003 | `products.db` | `products_data` |

```
                         Docker Compose
 ┌──────────────┬──────────────┬──────────────┬──────────────┐
 │  users-api   │   auth-api   │  orders-api  │ products-api │
 │ Python :8000 │  Java :8001  │   Go :8002   │   JS :8003   │
 │   users.db   │   auth.db    │  orders.db   │ products.db  │
 │ [users_data] │ [auth_data]  │[orders_data] │[products_data]│
 └──────────────┴──────────────┴──────────────┴──────────────┘
```

Las APIs no se comunican entre sí. Cada contenedor monta solo su propio volumen en `/data`.

## Estructura

```
├── docker-compose.yml
├── users-api-python/     main.py, requirements.txt, Dockerfile
├── auth-api-java/        src/..., pom.xml, Dockerfile
├── orders-api-go/        main.go, go.mod, Dockerfile
└── products-api-js/      index.js, package.json, Dockerfile
```

Cada API crea su base de datos y sus tablas automáticamente al arrancar (`CREATE TABLE IF NOT EXISTS`).

## Requisitos

- Docker Desktop encendido.

## Levantar y detener

```powershell
docker compose up -d --build     # construir y levantar los 4 servicios
docker compose ps                # ver el estado de los contenedores
docker compose logs -f           # ver los logs de todos
docker compose logs auth-api     # ver los logs de uno
docker compose stop              # detener (los datos se mantienen)
docker compose start             # volver a arrancar
docker compose down              # eliminar contenedores (los volúmenes se mantienen)
docker compose down -v           # eliminar contenedores Y volúmenes (borra los datos)
docker volume ls                 # ver los 4 volúmenes
```

La primera vez tarda unos minutos, sobre todo la Auth API por la descarga de Maven.

## Endpoints

### Users API (Python): http://localhost:8000
Documentación interactiva: http://localhost:8000/docs

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado de la API |
| POST | `/users` | Registrar usuario `{name, email, password}` |
| GET | `/users` | Listar usuarios |
| GET | `/users/{id}` | Consultar usuario |
| PUT | `/users/{id}` | Actualizar (cualquiera de `name`, `email`, `password`) |
| DELETE | `/users/{id}` | Eliminar usuario |

La contraseña se guarda con hash SHA-256 y nunca se devuelve en las respuestas.

### Auth API (Java): http://localhost:8001

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado de la API |
| POST | `/login` | Login `{username, password}`. Devuelve `valid: true` y un token (200) o `valid: false` (401) |
| POST | `/register` | Registrar credenciales `{username, password}` |
| GET | `/login-attempts` | Historial de intentos de login |

Al arrancar por primera vez se crea el usuario de prueba **admin / admin123**. `auth.db` guarda las credenciales con hash, las sesiones (tokens) y los intentos de login.

### Orders API (Go): http://localhost:8002

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado de la API |
| POST | `/orders` | Crear pedido `{customer, product, quantity, total}` |
| GET | `/orders` | Listar pedidos |
| GET | `/orders/{id}` | Consultar pedido |
| PATCH | `/orders/{id}/status` | Cambiar estado `{status}`: `pendiente`, `enviado`, `entregado`, `cancelado` |
| DELETE | `/orders/{id}` | Eliminar pedido |

### Products API (JavaScript): http://localhost:8003

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado de la API |
| POST | `/products` | Registrar producto `{name, description, price, stock}` |
| GET | `/products` | Listar productos |
| GET | `/products/{id}` | Consultar producto |
| PUT | `/products/{id}` | Actualizar (solo los campos enviados) |
| DELETE | `/products/{id}` | Eliminar producto |

## Guion de prueba (PowerShell)

```powershell
# ---- Users API ----
Invoke-RestMethod -Method Post -Uri http://localhost:8000/users -ContentType "application/json" -Body '{"name":"Ana","email":"ana@test.com","password":"1234"}'
Invoke-RestMethod http://localhost:8000/users
Invoke-RestMethod -Method Put -Uri http://localhost:8000/users/1 -ContentType "application/json" -Body '{"name":"Ana María"}'
Invoke-RestMethod http://localhost:8000/users/1

# ---- Auth API ----
Invoke-RestMethod -Method Post -Uri http://localhost:8001/login -ContentType "application/json" -Body '{"username":"admin","password":"admin123"}'
# Credenciales inválidas (responde 401 con valid:false)
curl.exe -s -X POST http://localhost:8001/login -H "Content-Type: application/json" -d '{\"username\":\"admin\",\"password\":\"mala\"}'
Invoke-RestMethod http://localhost:8001/login-attempts

# ---- Orders API ----
Invoke-RestMethod -Method Post -Uri http://localhost:8002/orders -ContentType "application/json" -Body '{"customer":"Ana","product":"Laptop","quantity":2,"total":2401}'
Invoke-RestMethod http://localhost:8002/orders
Invoke-RestMethod -Method Patch -Uri http://localhost:8002/orders/1/status -ContentType "application/json" -Body '{"status":"enviado"}'

# ---- Products API ----
Invoke-RestMethod -Method Post -Uri http://localhost:8003/products -ContentType "application/json" -Body '{"name":"Laptop","description":"15 pulgadas","price":1200.5,"stock":10}'
Invoke-RestMethod http://localhost:8003/products
Invoke-RestMethod -Method Put -Uri http://localhost:8003/products/1 -ContentType "application/json" -Body '{"stock":8}'

# ---- Eliminar (ejemplo) ----
# Invoke-RestMethod -Method Delete -Uri http://localhost:8003/products/1
```

## Demostrar la persistencia

```powershell
# 1. Con datos ya creados, eliminar y recrear los contenedores
docker compose down
docker compose up -d

# 2. Los datos siguen ahí
Invoke-RestMethod http://localhost:8000/users
Invoke-RestMethod http://localhost:8002/orders
Invoke-RestMethod http://localhost:8003/products

# 3. Ver el archivo SQLite dentro de un contenedor
docker compose exec users-api ls -l /data
```

Los datos solo se borran con `docker compose down -v`, que elimina los volúmenes.
