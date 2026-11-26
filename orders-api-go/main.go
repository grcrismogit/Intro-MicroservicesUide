package main

import (
	"database/sql"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite" // driver SQLite escrito en Go puro (no necesita CGO)
)

type Order struct {
	ID        int64   `json:"id"`
	Customer  string  `json:"customer"`
	Product   string  `json:"product"`
	Quantity  int     `json:"quantity"`
	Total     float64 `json:"total"`
	Status    string  `json:"status"`
	CreatedAt string  `json:"created_at"`
	UpdatedAt string  `json:"updated_at"`
}

var validStatus = map[string]bool{"pendiente": true, "enviado": true, "entregado": true, "cancelado": true}

var db *sql.DB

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

const selectOrder = "SELECT id, customer, product, quantity, total, status, created_at, updated_at FROM orders"

func scanOrder(row interface{ Scan(...any) error }) (Order, error) {
	var o Order
	err := row.Scan(&o.ID, &o.Customer, &o.Product, &o.Quantity, &o.Total, &o.Status, &o.CreatedAt, &o.UpdatedAt)
	return o, err
}

func findOrder(id string) (Order, error) {
	return scanOrder(db.QueryRow(selectOrder+" WHERE id = ?", id))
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
	res, err := db.Exec(
		"INSERT INTO orders (customer, product, quantity, total, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
		o.Customer, o.Product, o.Quantity, o.Total, o.Status, now, now)
	if err != nil {
		errorJSON(w, 500, err.Error())
		return
	}
	id, _ := res.LastInsertId()
	o.ID, o.CreatedAt, o.UpdatedAt = id, now, now
	writeJSON(w, 201, o)
}

// GET /orders
func listOrders(w http.ResponseWriter, r *http.Request) {
	rows, err := db.Query(selectOrder + " ORDER BY id")
	if err != nil {
		errorJSON(w, 500, err.Error())
		return
	}
	defer rows.Close()
	orders := []Order{}
	for rows.Next() {
		o, err := scanOrder(rows)
		if err != nil {
			errorJSON(w, 500, err.Error())
			return
		}
		orders = append(orders, o)
	}
	writeJSON(w, 200, orders)
}

// GET /orders/{id}
func getOrder(w http.ResponseWriter, r *http.Request) {
	o, err := findOrder(r.PathValue("id"))
	if errors.Is(err, sql.ErrNoRows) {
		errorJSON(w, 404, "Pedido no encontrado")
		return
	} else if err != nil {
		errorJSON(w, 500, err.Error())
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
	res, err := db.Exec("UPDATE orders SET status = ?, updated_at = ? WHERE id = ?",
		body.Status, time.Now().UTC().Format(time.RFC3339), r.PathValue("id"))
	if err != nil {
		errorJSON(w, 500, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		errorJSON(w, 404, "Pedido no encontrado")
		return
	}
	getOrder(w, r)
}

// DELETE /orders/{id}
func deleteOrder(w http.ResponseWriter, r *http.Request) {
	res, err := db.Exec("DELETE FROM orders WHERE id = ?", r.PathValue("id"))
	if err != nil {
		errorJSON(w, 500, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		errorJSON(w, 404, "Pedido no encontrado")
		return
	}
	writeJSON(w, 200, map[string]string{"message": "Pedido " + r.PathValue("id") + " eliminado"})
}

func main() {
	dbPath := env("DB_PATH", "orders.db")
	port := env("PORT", "8002")

	if err := os.MkdirAll(filepath.Dir(dbPath), 0o755); err != nil {
		log.Fatal(err)
	}
	var err error
	db, err = sql.Open("sqlite", dbPath)
	if err != nil {
		log.Fatal(err)
	}
	db.SetMaxOpenConns(1) // SQLite: una conexión evita bloqueos de escritura

	_, err = db.Exec(`CREATE TABLE IF NOT EXISTS orders (
		id         INTEGER PRIMARY KEY AUTOINCREMENT,
		customer   TEXT    NOT NULL,
		product    TEXT    NOT NULL,
		quantity   INTEGER NOT NULL,
		total      REAL    NOT NULL DEFAULT 0,
		status     TEXT    NOT NULL DEFAULT 'pendiente',
		created_at TEXT    NOT NULL,
		updated_at TEXT    NOT NULL
	)`)
	if err != nil {
		log.Fatal("No se pudo crear la tabla: ", err)
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, 200, map[string]string{"service": "orders-api", "lang": "go", "db": dbPath, "status": "ok"})
	})
	mux.HandleFunc("POST /orders", createOrder)
	mux.HandleFunc("GET /orders", listOrders)
	mux.HandleFunc("GET /orders/{id}", getOrder)
	mux.HandleFunc("PATCH /orders/{id}/status", updateStatus)
	mux.HandleFunc("DELETE /orders/{id}", deleteOrder)

	log.Printf("Orders API escuchando en :%s (db: %s)", port, dbPath)
	log.Fatal(http.ListenAndServe(":"+port, mux))
}
