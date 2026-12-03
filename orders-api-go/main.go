package main

import (
	"context"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"os"
	"time"
)

type Order struct {
	ID        int64   `json:"id"         dynamodbav:"id"`
	Customer  string  `json:"customer"   dynamodbav:"customer"`
	Product   string  `json:"product"    dynamodbav:"product"`
	Quantity  int     `json:"quantity"   dynamodbav:"quantity"`
	Total     float64 `json:"total"      dynamodbav:"total"`
	Status    string  `json:"status"     dynamodbav:"status"`
	CreatedAt string  `json:"created_at" dynamodbav:"created_at"`
	UpdatedAt string  `json:"updated_at" dynamodbav:"updated_at"`
}

var validStatus = map[string]bool{"pendiente": true, "enviado": true, "entregado": true, "cancelado": true}

// store es SQLite en local o DynamoDB en AWS, según DB_ENGINE (ver store.go)
var store Store

func env(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(v)
}

func errorJSON(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}

// storeError responde 404 si el pedido no existe y 500 en cualquier otro caso (queda en el log / CloudWatch).
func storeError(w http.ResponseWriter, err error) {
	if errors.Is(err, ErrNotFound) {
		errorJSON(w, 404, "Pedido no encontrado")
		return
	}
	log.Printf("error de base de datos: %v", err)
	errorJSON(w, 500, err.Error())
}

// POST /orders
func createOrder(w http.ResponseWriter, r *http.Request) {
	var o Order
	if err := json.NewDecoder(r.Body).Decode(&o); err != nil || o.Customer == "" || o.Product == "" || o.Quantity <= 0 {
		errorJSON(w, 400, "Se requiere customer, product, quantity > 0 y total")
		return
	}
	if o.Status == "" {
		o.Status = "pendiente"
	}
	if !validStatus[o.Status] {
		errorJSON(w, 400, "status debe ser: pendiente, enviado, entregado o cancelado")
		return
	}
	now := time.Now().UTC().Format(time.RFC3339)
	o.CreatedAt, o.UpdatedAt = now, now
	o, err := store.Create(r.Context(), o)
	if err != nil {
		storeError(w, err)
		return
	}
	writeJSON(w, 201, o)
}

// GET /orders
func listOrders(w http.ResponseWriter, r *http.Request) {
	orders, err := store.List(r.Context())
	if err != nil {
		storeError(w, err)
		return
	}
	writeJSON(w, 200, orders)
}

// GET /orders/{id}
func getOrder(w http.ResponseWriter, r *http.Request) {
	o, err := store.Get(r.Context(), r.PathValue("id"))
	if err != nil {
		storeError(w, err)
		return
	}
	writeJSON(w, 200, o)
}

// PATCH /orders/{id}/status
func updateStatus(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Status string `json:"status"`
	}
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil || !validStatus[body.Status] {
		errorJSON(w, 400, "status debe ser: pendiente, enviado, entregado o cancelado")
		return
	}
	err := store.UpdateStatus(r.Context(), r.PathValue("id"), body.Status, time.Now().UTC().Format(time.RFC3339))
	if err != nil {
		storeError(w, err)
		return
	}
	getOrder(w, r)
}

// DELETE /orders/{id}
func deleteOrder(w http.ResponseWriter, r *http.Request) {
	if err := store.Delete(r.Context(), r.PathValue("id")); err != nil {
		storeError(w, err)
		return
	}
	writeJSON(w, 200, map[string]string{"message": "Pedido " + r.PathValue("id") + " eliminado"})
}

func main() {
	port := env("PORT", "8002")
	engine := env("DB_ENGINE", "sqlite")
	ctx := context.Background()

	var err error
	store, err = newStore(ctx)
	if err != nil {
		log.Fatal(err)
	}
	if err := store.Init(ctx); err != nil {
		log.Fatal("No se pudo preparar la base de datos: ", err)
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, 200, map[string]string{"service": "orders-api", "lang": "go", "engine": engine, "db": store.Describe(), "status": "ok"})
	})
	mux.HandleFunc("POST /orders", createOrder)
	mux.HandleFunc("GET /orders", listOrders)
	mux.HandleFunc("GET /orders/{id}", getOrder)
	mux.HandleFunc("PATCH /orders/{id}/status", updateStatus)
	mux.HandleFunc("DELETE /orders/{id}", deleteOrder)

	log.Printf("Orders API escuchando en :%s (%s)", port, store.Describe())
	log.Fatal(http.ListenAndServe(":"+port, mux))
}
