# Orders API - Go 1.23 + SQLite (local) o DynamoDB (AWS) según DB_ENGINE
# Etapa 1: compilar un binario estático
FROM golang:1.23-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
RUN go mod tidy && CGO_ENABLED=0 GOOS=linux go build -o /orders-api .

# Etapa 2: imagen mínima con solo el binario
FROM alpine:3.20
WORKDIR /app
COPY --from=build /orders-api .

ENV DB_PATH=/data/orders.db \
    PORT=8002 \
    DB_ENGINE=sqlite
# Certificados raíz: necesarios para hablar HTTPS con DynamoDB
RUN apk add --no-cache ca-certificates && mkdir -p /data
VOLUME ["/data"]

EXPOSE 8002
ENTRYPOINT ["./orders-api"]
