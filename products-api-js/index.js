const fs = require('fs');
const path = require('path');
const express = require('express');
const Database = require('better-sqlite3');

const PORT = process.env.PORT || 8003;
const DB_PATH = process.env.DB_PATH || 'products.db';

// ---------- Base de datos SQLite ----------
fs.mkdirSync(path.dirname(DB_PATH), { recursive: true });
const db = new Database(DB_PATH);
db.exec(`
  CREATE TABLE IF NOT EXISTS products (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT    NOT NULL,
    description TEXT    NOT NULL DEFAULT '',
    price       REAL    NOT NULL,
    stock       INTEGER NOT NULL DEFAULT 0,
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
  )
`);

const findById = db.prepare('SELECT * FROM products WHERE id = ?');

// ---------- API ----------
const app = express();
app.use(express.json());

app.get('/health', (req, res) => {
  res.json({ service: 'products-api', lang: 'javascript', db: DB_PATH, status: 'ok' });
});

// Registrar producto
app.post('/products', (req, res) => {
  const { name, description = '', price, stock = 0 } = req.body;
  if (!name || typeof price !== 'number') {
    return res.status(400).json({ error: 'Se requiere name y price (número)' });
  }
  const info = db
    .prepare('INSERT INTO products (name, description, price, stock) VALUES (?, ?, ?, ?)')
    .run(name, description, price, stock);
  res.status(201).json(findById.get(info.lastInsertRowid));
});

// Listar productos
app.get('/products', (req, res) => {
  res.json(db.prepare('SELECT * FROM products ORDER BY id').all());
});

// Consultar por ID
app.get('/products/:id', (req, res) => {
  const product = findById.get(req.params.id);
  if (!product) return res.status(404).json({ error: 'Producto no encontrado' });
  res.json(product);
});

// Actualizar (solo los campos enviados)
app.put('/products/:id', (req, res) => {
  const current = findById.get(req.params.id);
  if (!current) return res.status(404).json({ error: 'Producto no encontrado' });

  const updated = { ...current, ...req.body };
  db.prepare('UPDATE products SET name = ?, description = ?, price = ?, stock = ? WHERE id = ?').run(
    updated.name,
    updated.description,
    updated.price,
    updated.stock,
    req.params.id
  );
  res.json(findById.get(req.params.id));
});

// Eliminar
app.delete('/products/:id', (req, res) => {
  const info = db.prepare('DELETE FROM products WHERE id = ?').run(req.params.id);
  if (info.changes === 0) return res.status(404).json({ error: 'Producto no encontrado' });
  res.json({ message: `Producto ${req.params.id} eliminado` });
});

app.listen(PORT, () => console.log(`Products API escuchando en :${PORT} (db: ${DB_PATH})`));
