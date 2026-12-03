// Capa de datos de la Products API.
//
// Una sola API, dos motores. La variable de entorno DB_ENGINE decide cuál se usa:
//   DB_ENGINE=sqlite   (por defecto) -> archivo SQLite en DB_PATH       (local / Docker Compose)
//   DB_ENGINE=dynamodb               -> tabla DynamoDB en DYNAMODB_TABLE (AWS / Fargate)
//
// Los dos repositorios tienen los mismos métodos (todos async), así index.js no cambia.

const fs = require('fs');
const path = require('path');

const nowIso = () => new Date().toISOString().replace('T', ' ').slice(0, 19);

// ---------------------------------------------------------------------------
// SQLite (local)
// ---------------------------------------------------------------------------
function sqliteRepo(dbPath) {
  const Database = require('better-sqlite3');
  fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  const db = new Database(dbPath);
  const findById = () => db.prepare('SELECT * FROM products WHERE id = ?');

  return {
    description: `sqlite:${dbPath}`,

    async init() {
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
    },

    async create({ name, description, price, stock }) {
      const info = db
        .prepare('INSERT INTO products (name, description, price, stock) VALUES (?, ?, ?, ?)')
        .run(name, description, price, stock);
      return findById().get(info.lastInsertRowid);
    },

    async list() {
      return db.prepare('SELECT * FROM products ORDER BY id').all();
    },

    async get(id) {
      return findById().get(id) || null;
    },

    async update(id, p) {
      db.prepare('UPDATE products SET name = ?, description = ?, price = ?, stock = ? WHERE id = ?').run(
        p.name, p.description, p.price, p.stock, id
      );
      return findById().get(id) || null;
    },

    async remove(id) {
      return db.prepare('DELETE FROM products WHERE id = ?').run(id).changes > 0;
    },
  };
}

// ---------------------------------------------------------------------------
// DynamoDB (AWS)
// Clave de partición `id` (Number). El ítem id=0 es un contador atómico (`seq`)
// porque DynamoDB no tiene AUTOINCREMENT; se filtra en los listados.
// ---------------------------------------------------------------------------
function dynamoRepo(tableName, region, endpoint) {
  const { DynamoDBClient, DescribeTableCommand } = require('@aws-sdk/client-dynamodb');
  const {
    DynamoDBDocumentClient, GetCommand, PutCommand, ScanCommand, UpdateCommand, DeleteCommand,
  } = require('@aws-sdk/lib-dynamodb');

  const client = new DynamoDBClient({ region, ...(endpoint ? { endpoint } : {}) });
  const doc = DynamoDBDocumentClient.from(client);
  const COUNTER_ID = 0;

  const toId = (id) => Number(id);
  const valid = (id) => Number.isInteger(toId(id)) && toId(id) > 0;

  async function nextId() {
    const out = await doc.send(new UpdateCommand({
      TableName: tableName,
      Key: { id: COUNTER_ID },
      UpdateExpression: 'ADD seq :one',
      ExpressionAttributeValues: { ':one': 1 },
      ReturnValues: 'UPDATED_NEW',
    }));
    return Number(out.Attributes.seq);
  }

  async function get(id) {
    if (!valid(id)) return null;
    const out = await doc.send(new GetCommand({ TableName: tableName, Key: { id: toId(id) } }));
    return out.Item || null;
  }

  return {
    description: `dynamodb:${tableName}`,

    async init() {
      // La tabla la crean los scripts de aws/. Aquí solo verificamos que existe.
      await client.send(new DescribeTableCommand({ TableName: tableName }));
    },

    async create({ name, description, price, stock }) {
      const item = { id: await nextId(), name, description, price, stock, created_at: nowIso() };
      await doc.send(new PutCommand({ TableName: tableName, Item: item }));
      return item;
    },

    async list() {
      const items = [];
      let ExclusiveStartKey;
      do {
        const out = await doc.send(new ScanCommand({ TableName: tableName, ExclusiveStartKey }));
        items.push(...(out.Items || []));
        ExclusiveStartKey = out.LastEvaluatedKey;
      } while (ExclusiveStartKey);
      return items.filter((i) => i.id !== COUNTER_ID).sort((a, b) => a.id - b.id);
    },

    get,

    async update(id, p) {
      if (!valid(id)) return null;
      await doc.send(new UpdateCommand({
        TableName: tableName,
        Key: { id: toId(id) },
        UpdateExpression: 'SET #n = :n, description = :d, price = :p, stock = :s',
        ExpressionAttributeNames: { '#n': 'name' }, // "name" es palabra reservada en DynamoDB
        ExpressionAttributeValues: { ':n': p.name, ':d': p.description, ':p': p.price, ':s': p.stock },
      }));
      return get(id);
    },

    async remove(id) {
      if (!valid(id)) return false;
      const out = await doc.send(new DeleteCommand({
        TableName: tableName, Key: { id: toId(id) }, ReturnValues: 'ALL_OLD',
      }));
      return Boolean(out.Attributes);
    },
  };
}

// ---------------------------------------------------------------------------
function buildRepo() {
  const engine = (process.env.DB_ENGINE || 'sqlite').toLowerCase();
  if (engine === 'dynamodb') {
    return dynamoRepo(
      process.env.DYNAMODB_TABLE || 'products_table',
      process.env.AWS_REGION || 'us-east-1',
      process.env.DYNAMODB_ENDPOINT || undefined
    );
  }
  if (engine === 'sqlite') return sqliteRepo(process.env.DB_PATH || 'products.db');
  throw new Error(`DB_ENGINE no soportado: ${engine} (usa sqlite o dynamodb)`);
}

module.exports = { buildRepo };
