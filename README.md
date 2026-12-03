# Microservicios multilenguaje: de Docker Compose + SQLite a AWS ECS Fargate + DynamoDB

Cuatro APIs REST independientes, cada una en un lenguaje distinto. **El mismo código** corre en dos entornos y la base de datos se elige con la variable de entorno `DB_ENGINE`:

| Entorno | Dónde corre | Base de datos | `DB_ENGINE` |
|---|---|---|---|
| Local | Docker Compose | SQLite (un archivo por API, en su propio volumen) | `sqlite` |
| Nube | Amazon ECS con AWS Fargate (imágenes en Amazon ECR) | Amazon DynamoDB (una tabla por API) | `dynamodb` |

| API | Lenguaje | Framework | Funcionalidad | Puerto | SQLite (local) | DynamoDB (AWS) |
|---|---|---|---|---|---|---|
| Users API | Python 3.12 | FastAPI + boto3 | CRUD de usuarios | 8000 | `users.db` | `users_table` |
| Auth API | Java 21 | Spring Boot + AWS SDK v2 | Login y registro | 8001 | `auth.db` | `auth_table` |
| Orders API | Go 1.23 | net/http + AWS SDK Go v2 | CRUD de pedidos | 8002 | `orders.db` | `orders_table` |
| Products API | JavaScript (Node 20) | Express + AWS SDK JS v3 | CRUD de productos | 8003 | `products.db` | `products_table` |

## Arquitectura

### Local

```
                         Docker Compose
 ┌──────────────┬──────────────┬──────────────┬───────────────┐
 │  users-api   │   auth-api   │  orders-api  │ products-api  │
 │ Python :8000 │  Java :8001  │   Go :8002   │   JS :8003    │
 │   users.db   │   auth.db    │  orders.db   │  products.db  │
 │ [users_data] │ [auth_data]  │[orders_data] │[products_data]│
 └──────────────┴──────────────┴──────────────┴───────────────┘
```

### AWS

```
 Internet ──► Grupo de seguridad microservicios-sg (TCP 8000-8003)
                 │
   ┌─────────────┴──────── Clúster ECS: microservicios-cluster (AWS Fargate) ────────────────┐
   │  Servicio users-api     Servicio auth-api     Servicio orders-api   Servicio products-api │
   │  tarea :8000 (IP pública) tarea :8001         tarea :8002           tarea :8003            │
   │  rol users-api-task-role  auth-api-task-role  orders-api-task-role  products-api-task-role │
   └──────┬───────────────────────┬──────────────────────┬─────────────────────┬────────────────┘
          │ (IAM: solo su tabla)  │                      │                     │
          ▼                       ▼                      ▼                     ▼
     users_table             auth_table            orders_table         products_table   ← Amazon DynamoDB

   Imágenes: Amazon ECR (users-api, auth-api, orders-api, products-api)
   Logs:     CloudWatch Logs (/ecs/users-api, /ecs/auth-api, /ecs/orders-api, /ecs/products-api)
```

- Cada servicio Fargate tiene 1 tarea con **IP pública** en la VPC por defecto. Así se accede directo a `http://IP:puerto`, sin balanceador (más barato y suficiente para la actividad).
- Cada tarea tiene **su propio rol IAM**. La política de cada rol solo permite operar sobre **su** tabla (`arn:aws:dynamodb:...:table/users_table`, etc.), así un microservicio no puede leer la base de otro.
- La aplicación no tiene credenciales en el código: el AWS SDK las toma del rol de la tarea automáticamente.

## Cómo se cambia de base de datos sin duplicar la API

Cada API tiene una **capa de datos** con dos implementaciones de la misma interfaz. Al arrancar, lee `DB_ENGINE` y crea la que corresponde. Los endpoints no cambian.

| API | Interfaz / fábrica | SQLite | DynamoDB |
|---|---|---|---|
| Users (Python) | `db.py` → `build_repo()` | `SqliteUserRepo` | `DynamoUserRepo` |
| Auth (Java) | `AuthStore` (Spring elige el bean con `@ConditionalOnProperty`) | `SqliteAuthStore` | `DynamoAuthStore` |
| Orders (Go) | `store.go` → `Store`, `newStore()` | `sqliteStore` | `dynamoStore` |
| Products (JS) | `db.js` → `buildRepo()` | `sqliteRepo` | `dynamoRepo` |

Variables de entorno:

| Variable | Uso | Ejemplo |
|---|---|---|
| `DB_ENGINE` | `sqlite` (por defecto) o `dynamodb` | `dynamodb` |
| `DB_PATH` | Archivo SQLite (solo modo sqlite) | `/data/users.db` |
| `DYNAMODB_TABLE` | Tabla de la API (solo modo dynamodb) | `users_table` |
| `AWS_REGION` | Región de la tabla | `us-east-1` |
| `DYNAMODB_ENDPOINT` | Opcional, solo para DynamoDB Local | `http://dynamodb-local:8000` |

### Diseño de las tablas DynamoDB

| Tabla | Clave de partición | Contenido |
|---|---|---|
| `users_table` | `id` (Number) | Un ítem por usuario: `name`, `email`, `password_hash`, `created_at` |
| `orders_table` | `id` (Number) | Un ítem por pedido: `customer`, `product`, `quantity`, `total`, `status`, fechas |
| `products_table` | `id` (Number) | Un ítem por producto: `name`, `description`, `price`, `stock`, `created_at` |
| `auth_table` | `pk` (String) | Diseño de tabla única: `CRED#usuario`, `SESSION#token`, `ATTEMPT#n` |

DynamoDB no tiene `AUTOINCREMENT`. Para mantener los mismos ids numéricos que en SQLite (1, 2, 3...), cada tabla guarda un **contador atómico** (`id = 0` en las tablas numéricas, `COUNTER#attempts` en `auth_table`). El contador se incrementa con `UpdateItem ... ADD seq :1` y no aparece en los listados.

## Estructura

```
├── docker-compose.yml             entorno local (SQLite + 4 volúmenes)
├── docker-compose.dynamodb.yml    opcional: probar el modo DynamoDB en local con DynamoDB Local
├── users-api-python/              main.py, db.py, requirements.txt, Dockerfile
├── auth-api-java/                 src/..., pom.xml, Dockerfile
├── orders-api-go/                 main.go, store.go, go.mod, Dockerfile
├── products-api-js/               index.js, db.js, package.json, Dockerfile
├── aws/
│   ├── _comun.ps1                 configuración (región, nombres, AWS Academy)
│   ├── 01-dynamodb.ps1            crea las 4 tablas
│   ├── 02-ecr.ps1                 crea los repos ECR, construye y sube las imágenes
│   ├── 03-iam.ps1                 rol de ejecución + un rol por servicio (solo su tabla)
│   ├── 04-ecs.ps1                 clúster, grupo de seguridad, task definitions, servicios Fargate
│   ├── 05-endpoints.ps1           IP pública y URL de cada API
│   ├── 06-probar.ps1              prueba los endpoints CRUD
│   ├── 07-reemplazar-tareas.ps1   reemplaza las tareas y demuestra la persistencia
│   ├── 08-logs.ps1                consulta CloudWatch Logs
│   ├── 99-limpiar.ps1             borra todos los recursos
│   ├── desplegar-todo.ps1         ejecuta 01 → 04
│   ├── task-definitions/*.json    definiciones de tarea de ECS (plantillas)
│   └── iam/*.json                 política de confianza y política de acceso a DynamoDB
├── GUIA-AWS.md                    paso a paso del despliegue + guion del video
└── GUIA.md                        guía de la actividad anterior (parte local)
```

## Parte 1: ejecución local (SQLite)

Requisito: Docker Desktop encendido.

```powershell
docker compose up -d --build     # construir y levantar los 4 servicios
docker compose ps                # estado
docker compose logs -f           # logs
docker volume ls                 # los 4 volúmenes
docker compose down              # detener (los datos siguen en los volúmenes)
docker compose down -v           # detener y BORRAR los datos
```

Probar todo de una vez: `.\aws\06-probar.ps1 -Local`

### Opcional: probar el modo DynamoDB en tu PC

```powershell
docker compose -f docker-compose.yml -f docker-compose.dynamodb.yml up -d --build
.\aws\06-probar.ps1 -Local
Invoke-RestMethod http://localhost:8000/health    # "engine": "dynamodb"
docker compose -f docker-compose.yml -f docker-compose.dynamodb.yml down
```

## Partes 2 a 5: despliegue en AWS

Requisitos: cuenta de AWS (o AWS Academy Learner Lab), [AWS CLI v2](https://aws.amazon.com/cli/) configurado con `aws configure` y Docker Desktop.

```powershell
# Permitir ejecutar los scripts en esta ventana de PowerShell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

.\aws\desplegar-todo.ps1          # tablas, ECR, IAM, clúster y servicios (10-15 min la primera vez)
.\aws\06-probar.ps1               # prueba los CRUD contra AWS
.\aws\07-reemplazar-tareas.ps1    # reemplaza las tareas y muestra que los datos siguen
.\aws\08-logs.ps1                 # logs en CloudWatch
.\aws\99-limpiar.ps1              # BORRAR todo al terminar
```

> **AWS Academy:** abre `aws/_comun.ps1` y pon `$UseLabRole = $true`. Copia las credenciales de "AWS Details" del Learner Lab en `%USERPROFILE%\.aws\credentials` (caducan cada 4 horas).

El paso a paso con capturas a tomar, el guion del video y los errores frecuentes están en **[GUIA-AWS.md](GUIA-AWS.md)**.

## Endpoints

### Users API (Python): puerto 8000
| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado y base de datos en uso |
| POST | `/users` | Registrar `{name, email, password}` |
| GET | `/users` | Listar |
| GET | `/users/{id}` | Consultar |
| PUT | `/users/{id}` | Actualizar (cualquiera de `name`, `email`, `password`) |
| DELETE | `/users/{id}` | Eliminar |

Documentación interactiva: `http://<host>:8000/docs`

### Auth API (Java): puerto 8001
| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado y base de datos en uso |
| POST | `/register` | Registrar `{username, password}` |
| POST | `/login` | Login `{username, password}`: `valid: true` + token (200) o `valid: false` (401) |
| GET | `/login-attempts` | Historial de intentos |

Usuario de prueba creado al arrancar: **admin / admin123**.

### Orders API (Go): puerto 8002
| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado y base de datos en uso |
| POST | `/orders` | Crear `{customer, product, quantity, total}` |
| GET | `/orders` | Listar |
| GET | `/orders/{id}` | Consultar |
| PATCH | `/orders/{id}/status` | Cambiar estado: `pendiente`, `enviado`, `entregado`, `cancelado` |
| DELETE | `/orders/{id}` | Eliminar |

### Products API (JavaScript): puerto 8003
| Método | Ruta | Descripción |
|---|---|---|
| GET | `/health` | Estado y base de datos en uso |
| POST | `/products` | Registrar `{name, description, price, stock}` |
| GET | `/products` | Listar |
| GET | `/products/{id}` | Consultar |
| PUT | `/products/{id}` | Actualizar (solo los campos enviados) |
| DELETE | `/products/{id}` | Eliminar |

## Seguridad

- No hay credenciales de AWS en el repositorio: las tareas usan roles IAM y en tu PC AWS CLI usa `%USERPROFILE%\.aws\credentials`, que está fuera del proyecto.
- Las contraseñas se guardan como hash SHA-256 y nunca se devuelven.
- `aws/.tmp/` (archivos generados con tu número de cuenta) está en `.gitignore`.
