# Orders API (Go + SQLite)

**Hace una sola cosa:** gestionar pedidos.

## Contrato (lo único que ven los demás)

| Método | Ruta | Body |
|---|---|---|
| GET | `/health` | |
| POST | `/orders` | `{"customer","product","quantity","total"}` |
| GET | `/orders` | |
| GET | `/orders/{id}` | |
| PATCH | `/orders/{id}/status` | `{"status"}`: `pendiente`, `enviado`, `entregado` o `cancelado` |
| DELETE | `/orders/{id}` | |

Base de datos: `orders.db` (SQLite), en `/data` dentro del contenedor.

## Construir y correr este servicio solo

```powershell
docker build -t orders-api .
docker run -d --name orders-api -p 8002:8002 -v orders_data:/data orders-api
docker logs orders-api
```

Sin Docker (con Go 1.23): `go mod tidy` y `go run .`

## Base de datos: SQLite o DynamoDB

La misma imagen sirve para los dos entornos. Se elige con `DB_ENGINE`:

```powershell
# Local (por defecto): SQLite en /data
docker run -d -p 8002:8002 -v datos:/data orders-api
# AWS: DynamoDB (en ECS las credenciales salen del rol IAM de la tarea)
docker run -d -p 8002:8002 -e DB_ENGINE=dynamodb -e DYNAMODB_TABLE=orders_table -e AWS_REGION=us-east-1 orders-api
```

Ver el README principal para la tabla de variables y el despliegue en ECS Fargate.
