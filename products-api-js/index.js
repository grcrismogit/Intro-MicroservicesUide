const express = require('express');
const { buildRepo } = require('./db');

const PORT = process.env.PORT || 8003;
const ENGINE = process.env.DB_ENGINE || 'sqlite';

// SQLite en local o DynamoDB en AWS, según DB_ENGINE (ver db.js)
const repo = buildRepo();

// ---------- API ----------
const app = express();
app.use(express.json());

// Express 4 no captura errores de funciones async: este envoltorio los pasa al manejador de errores
const h = (fn) => (req, res, next) => fn(req, res, next).catch(next);

app.get('/health', (req, res) => {
  res.json({ service: 'products-api', lang: 'javascript', engine: ENGINE, db: repo.description, status: 'ok' });
});

// Registrar producto
app.post('/products', h(async (req, res) => {
  const { name, description = '', price, stock = 0 } = req.body;
  if (!name || typeof price !== 'number') {
    return res.status(400).json({ error: 'Se requiere name y price (número)' });
  }
  res.status(201).json(await repo.create({ name, description, price, stock }));
}));

// Listar productos
app.get('/products', h(async (req, res) => {
  res.json(await repo.list());
}));

// Consultar por ID
app.get('/products/:id', h(async (req, res) => {
  const product = await repo.get(req.params.id);
  if (!product) return res.status(404).json({ error: 'Producto no encontrado' });
  res.json(product);
}));

// Actualizar (solo los campos enviados)
app.put('/products/:id', h(async (req, res) => {
  const current = await repo.get(req.params.id);
  if (!current) return res.status(404).json({ error: 'Producto no encontrado' });

  const { name, description, price, stock } = { ...current, ...req.body };
  res.json(await repo.update(req.params.id, { name, description, price, stock }));
}));

// Eliminar
app.delete('/products/:id', h(async (req, res) => {
  if (!(await repo.remove(req.params.id))) return res.status(404).json({ error: 'Producto no encontrado' });
  res.json({ message: `Producto ${req.params.id} eliminado` });
}));

// Errores inesperados (por ejemplo, sin permisos sobre la tabla): se registran en CloudWatch
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: err.message });
});

repo
  .init()
  .then(() => app.listen(PORT, () => console.log(`Products API escuchando en :${PORT} (${repo.description})`)))
  .catch((err) => {
    console.error('No se pudo conectar a la base de datos:', err);
    process.exit(1);
  });
