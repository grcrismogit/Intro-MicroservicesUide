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
