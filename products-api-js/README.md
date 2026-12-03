# Products API (JavaScript + Express + SQLite)

**Hace una sola cosa:** gestionar productos.

## Contrato (lo único que ven los demás)

| Método | Ruta | Body |
|---|---|---|
| GET | `/health` | |
| POST | `/products` | `{"name","description","price","stock"}` |
| GET | `/products` | |
| GET | `/products/{id}` | |
| PUT | `/products/{id}` | solo los campos que cambian |
| DELETE | `/products/{id}` | |

Base de datos: `products.db` (SQLite), en `/data` dentro del contenedor.

## Construir y correr este servicio solo

```powershell
docker build -t products-api .
docker run -d --name products-api -p 8003:8003 -v products_data:/data products-api
docker logs products-api
```

Sin Docker (con Node 20): `npm install` y `npm start`.

## Base de datos: SQLite o DynamoDB

La misma imagen sirve para los dos entornos. Se elige con `DB_ENGINE`:

```powershell
# Local (por defecto): SQLite en /data
docker run -d -p 8003:8003 -v datos:/data products-api
# AWS: DynamoDB (en ECS las credenciales salen del rol IAM de la tarea)
docker run -d -p 8003:8003 -e DB_ENGINE=dynamodb -e DYNAMODB_TABLE=products_table -e AWS_REGION=us-east-1 products-api
```

Ver el README principal para la tabla de variables y el despliegue en ECS Fargate.
