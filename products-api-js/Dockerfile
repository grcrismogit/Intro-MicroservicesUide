# Products API - Node.js 20 + Express + SQLite (better-sqlite3)
FROM node:20-slim

ENV NODE_ENV=production \
    DB_PATH=/data/products.db \
    PORT=8003

WORKDIR /app

# Dependencias
COPY package.json ./
RUN npm install --omit=dev

# Código
COPY index.js ./

# Carpeta de la base de datos, con permisos para el usuario "node"
RUN mkdir -p /data && chown node:node /data
VOLUME ["/data"]

USER node
EXPOSE 8003
CMD ["node", "index.js"]
