package main

// Capa de datos de la Orders API.
//
// Una sola API, dos motores. La variable de entorno DB_ENGINE decide cuál se usa:
//   DB_ENGINE=sqlite   (por defecto) -> archivo SQLite en DB_PATH         (local / Docker Compose)
//   DB_ENGINE=dynamodb               -> tabla DynamoDB en DYNAMODB_TABLE  (AWS / Fargate)
//
// Los dos implementan la interfaz Store, así los handlers de main.go no cambian.

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"

	_ "modernc.org/sqlite" // driver SQLite escrito en Go puro (no necesita CGO)
)

// ErrNotFound se devuelve cuando el pedido no existe (en cualquiera de los dos motores).
var ErrNotFound = errors.New("pedido no encontrado")

type Store interface {
	Init(ctx context.Context) error
	Create(ctx context.Context, o Order) (Order, error)
	List(ctx context.Context) ([]Order, error)
	Get(ctx context.Context, id string) (Order, error)
	UpdateStatus(ctx context.Context, id, status, updatedAt string) error
	Delete(ctx context.Context, id string) error
	Describe() string
}

func newStore(ctx context.Context) (Store, error) {
	switch strings.ToLower(env("DB_ENGINE", "sqlite")) {
	case "sqlite":
		return newSQLiteStore(env("DB_PATH", "orders.db"))
	case "dynamodb":
		return newDynamoStore(ctx, env("DYNAMODB_TABLE", "orders_table"), env("AWS_REGION", "us-east-1"), os.Getenv("DYNAMODB_ENDPOINT"))
	default:
		return nil, fmt.Errorf("DB_ENGINE no soportado: %s (usa sqlite o dynamodb)", os.Getenv("DB_ENGINE"))
	}
}

// ---------------------------------------------------------------------------
// SQLite (local)
// ---------------------------------------------------------------------------
type sqliteStore struct {
	db   *sql.DB
	path string
}

const selectOrder = "SELECT id, customer, product, quantity, total, status, created_at, updated_at FROM orders"

func newSQLiteStore(path string) (*sqliteStore, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, err
	}
	db, err := sql.Open("sqlite", path)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1) // SQLite: una conexión evita bloqueos de escritura
	return &sqliteStore{db: db, path: path}, nil
}

func (s *sqliteStore) Describe() string { return "sqlite:" + s.path }

func (s *sqliteStore) Init(ctx context.Context) error {
	_, err := s.db.ExecContext(ctx, `CREATE TABLE IF NOT EXISTS orders (
		id         INTEGER PRIMARY KEY AUTOINCREMENT,
		customer   TEXT    NOT NULL,
		product    TEXT    NOT NULL,
		quantity   INTEGER NOT NULL,
		total      REAL    NOT NULL DEFAULT 0,
		status     TEXT    NOT NULL DEFAULT 'pendiente',
		created_at TEXT    NOT NULL,
		updated_at TEXT    NOT NULL
	)`)
	return err
}

func scanOrder(row interface{ Scan(...any) error }) (Order, error) {
	var o Order
	err := row.Scan(&o.ID, &o.Customer, &o.Product, &o.Quantity, &o.Total, &o.Status, &o.CreatedAt, &o.UpdatedAt)
	return o, err
}

func (s *sqliteStore) Create(ctx context.Context, o Order) (Order, error) {
	res, err := s.db.ExecContext(ctx,
		"INSERT INTO orders (customer, product, quantity, total, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
		o.Customer, o.Product, o.Quantity, o.Total, o.Status, o.CreatedAt, o.UpdatedAt)
	if err != nil {
		return o, err
	}
	o.ID, _ = res.LastInsertId()
	return o, nil
}

func (s *sqliteStore) List(ctx context.Context) ([]Order, error) {
	rows, err := s.db.QueryContext(ctx, selectOrder+" ORDER BY id")
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	orders := []Order{}
	for rows.Next() {
		o, err := scanOrder(rows)
		if err != nil {
			return nil, err
		}
		orders = append(orders, o)
	}
	return orders, rows.Err()
}

func (s *sqliteStore) Get(ctx context.Context, id string) (Order, error) {
	o, err := scanOrder(s.db.QueryRowContext(ctx, selectOrder+" WHERE id = ?", id))
	if errors.Is(err, sql.ErrNoRows) {
		return o, ErrNotFound
	}
	return o, err
}

func (s *sqliteStore) UpdateStatus(ctx context.Context, id, status, updatedAt string) error {
	res, err := s.db.ExecContext(ctx, "UPDATE orders SET status = ?, updated_at = ? WHERE id = ?", status, updatedAt, id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return ErrNotFound
	}
	return nil
}

func (s *sqliteStore) Delete(ctx context.Context, id string) error {
	res, err := s.db.ExecContext(ctx, "DELETE FROM orders WHERE id = ?", id)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return ErrNotFound
	}
	return nil
}

// ---------------------------------------------------------------------------
// DynamoDB (AWS)
// Clave de partición `id` (Number). El ítem id=0 es un contador atómico (`seq`)
// porque DynamoDB no tiene AUTOINCREMENT; se filtra en los listados.
// ---------------------------------------------------------------------------
type dynamoStore struct {
	client *dynamodb.Client
	table  string
}

const counterID = "0"

func newDynamoStore(ctx context.Context, table, region, endpoint string) (*dynamoStore, error) {
	cfg, err := config.LoadDefaultConfig(ctx, config.WithRegion(region))
	if err != nil {
		return nil, err
	}
	client := dynamodb.NewFromConfig(cfg, func(o *dynamodb.Options) {
		if endpoint != "" { // opcional: DynamoDB Local para pruebas
			o.BaseEndpoint = aws.String(endpoint)
		}
	})
	return &dynamoStore{client: client, table: table}, nil
}

func (s *dynamoStore) Describe() string { return "dynamodb:" + s.table }

func (s *dynamoStore) Init(ctx context.Context) error {
	// La tabla la crean los scripts de aws/. Aquí solo verificamos que existe.
	_, err := s.client.DescribeTable(ctx, &dynamodb.DescribeTableInput{TableName: aws.String(s.table)})
	return err
}

// validID acepta solo enteros positivos (el 0 es el contador).
func validID(id string) bool {
	n, err := strconv.ParseInt(id, 10, 64)
	return err == nil && n > 0
}

func key(id string) map[string]types.AttributeValue {
	return map[string]types.AttributeValue{"id": &types.AttributeValueMemberN{Value: id}}
}

func (s *dynamoStore) nextID(ctx context.Context) (int64, error) {
	out, err := s.client.UpdateItem(ctx, &dynamodb.UpdateItemInput{
		TableName:                 aws.String(s.table),
		Key:                       key(counterID),
		UpdateExpression:          aws.String("ADD seq :one"),
		ExpressionAttributeValues: map[string]types.AttributeValue{":one": &types.AttributeValueMemberN{Value: "1"}},
		ReturnValues:              types.ReturnValueUpdatedNew,
	})
	if err != nil {
		return 0, err
	}
	var res struct {
		Seq int64 `dynamodbav:"seq"`
	}
	err = attributevalue.UnmarshalMap(out.Attributes, &res)
	return res.Seq, err
}

func (s *dynamoStore) Create(ctx context.Context, o Order) (Order, error) {
	id, err := s.nextID(ctx)
	if err != nil {
		return o, err
	}
	o.ID = id
	item, err := attributevalue.MarshalMap(o)
	if err != nil {
		return o, err
	}
	_, err = s.client.PutItem(ctx, &dynamodb.PutItemInput{TableName: aws.String(s.table), Item: item})
	return o, err
}

func (s *dynamoStore) List(ctx context.Context) ([]Order, error) {
	orders := []Order{}
	p := dynamodb.NewScanPaginator(s.client, &dynamodb.ScanInput{TableName: aws.String(s.table)})
	for p.HasMorePages() {
		page, err := p.NextPage(ctx)
		if err != nil {
			return nil, err
		}
		var batch []Order
		if err := attributevalue.UnmarshalListOfMaps(page.Items, &batch); err != nil {
			return nil, err
		}
		for _, o := range batch {
			if o.ID != 0 { // saltar el contador
				orders = append(orders, o)
			}
		}
	}
	sort.Slice(orders, func(i, j int) bool { return orders[i].ID < orders[j].ID })
	return orders, nil
}

func (s *dynamoStore) Get(ctx context.Context, id string) (Order, error) {
	var o Order
	if !validID(id) {
		return o, ErrNotFound
	}
	out, err := s.client.GetItem(ctx, &dynamodb.GetItemInput{TableName: aws.String(s.table), Key: key(id)})
	if err != nil {
		return o, err
	}
	if out.Item == nil {
		return o, ErrNotFound
	}
	err = attributevalue.UnmarshalMap(out.Item, &o)
	return o, err
}

func (s *dynamoStore) UpdateStatus(ctx context.Context, id, status, updatedAt string) error {
	if !validID(id) {
		return ErrNotFound
	}
	_, err := s.client.UpdateItem(ctx, &dynamodb.UpdateItemInput{
		TableName:                aws.String(s.table),
		Key:                      key(id),
		UpdateExpression:         aws.String("SET #st = :st, updated_at = :up"),
		ConditionExpression:      aws.String("attribute_exists(id)"), // no crear pedidos fantasma
		ExpressionAttributeNames: map[string]string{"#st": "status"}, // "status" es palabra reservada
		ExpressionAttributeValues: map[string]types.AttributeValue{
			":st": &types.AttributeValueMemberS{Value: status},
			":up": &types.AttributeValueMemberS{Value: updatedAt},
		},
	})
	var ccf *types.ConditionalCheckFailedException
	if errors.As(err, &ccf) {
		return ErrNotFound
	}
	return err
}

func (s *dynamoStore) Delete(ctx context.Context, id string) error {
	if !validID(id) {
		return ErrNotFound
	}
	out, err := s.client.DeleteItem(ctx, &dynamodb.DeleteItemInput{
		TableName:    aws.String(s.table),
		Key:          key(id),
		ReturnValues: types.ReturnValueAllOld,
	})
	if err != nil {
		return err
	}
	if len(out.Attributes) == 0 {
		return ErrNotFound
	}
	return nil
}
