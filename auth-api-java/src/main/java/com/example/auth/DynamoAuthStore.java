package com.example.auth;

import java.net.URI;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.dynamodb.DynamoDbClient;
import software.amazon.awssdk.services.dynamodb.DynamoDbClientBuilder;
import software.amazon.awssdk.services.dynamodb.model.AttributeValue;
import software.amazon.awssdk.services.dynamodb.model.ConditionalCheckFailedException;
import software.amazon.awssdk.services.dynamodb.model.DescribeTableRequest;
import software.amazon.awssdk.services.dynamodb.model.GetItemRequest;
import software.amazon.awssdk.services.dynamodb.model.PutItemRequest;
import software.amazon.awssdk.services.dynamodb.model.ReturnValue;
import software.amazon.awssdk.services.dynamodb.model.ScanRequest;
import software.amazon.awssdk.services.dynamodb.model.UpdateItemRequest;

/**
 * Motor AWS: una sola tabla DynamoDB (auth_table) con clave de partición "pk" (String).
 * Las tres "tablas" de SQLite se guardan en ella con un prefijo en la clave:
 *
 *   CRED#admin         -> username, password_hash
 *   SESSION#token      -> username, created_at
 *   ATTEMPT#15         -> id, username, success, created_at
 *   COUNTER#attempts   -> seq (contador atómico para los ids de los intentos)
 *
 * Se activa con DB_ENGINE=dynamodb. Las credenciales de AWS las da el rol IAM de la tarea ECS.
 */
@Component
@ConditionalOnProperty(name = "app.db-engine", havingValue = "dynamodb")
public class DynamoAuthStore implements AuthStore {

    private final DynamoDbClient client;
    private final String table;

    public DynamoAuthStore(@Value("${app.dynamodb.table}") String table,
                           @Value("${app.dynamodb.region}") String region,
                           @Value("${app.dynamodb.endpoint:}") String endpoint) {
        this.table = table;
        DynamoDbClientBuilder builder = DynamoDbClient.builder().region(Region.of(region));
        if (endpoint != null && !endpoint.isBlank()) { // opcional: DynamoDB Local para pruebas
            builder.endpointOverride(URI.create(endpoint));
        }
        this.client = builder.build();
    }

    private static AttributeValue s(String v) {
        return AttributeValue.fromS(v);
    }

    private static AttributeValue n(long v) {
        return AttributeValue.fromN(Long.toString(v));
    }

    @Override
    public void init() {
        // La tabla la crean los scripts de aws/. Aquí solo verificamos que existe.
        client.describeTable(DescribeTableRequest.builder().tableName(table).build());
    }

    @Override
    public boolean createUser(String username, String passwordHash) {
        try {
            client.putItem(PutItemRequest.builder()
                    .tableName(table)
                    .item(Map.of(
                            "pk", s("CRED#" + username),
                            "username", s(username),
                            "password_hash", s(passwordHash)))
                    .conditionExpression("attribute_not_exists(pk)") // no sobrescribir un usuario existente
                    .build());
            return true;
        } catch (ConditionalCheckFailedException e) {
            return false;
        }
    }

    @Override
    public boolean checkCredentials(String username, String passwordHash) {
        Map<String, AttributeValue> item = client.getItem(GetItemRequest.builder()
                .tableName(table)
                .key(Map.of("pk", s("CRED#" + username)))
                .consistentRead(true)
                .build()).item();
        return item != null && item.containsKey("password_hash")
                && passwordHash.equals(item.get("password_hash").s());
    }

    private long nextAttemptId() {
        Map<String, AttributeValue> attrs = client.updateItem(UpdateItemRequest.builder()
                .tableName(table)
                .key(Map.of("pk", s("COUNTER#attempts")))
                .updateExpression("ADD seq :one")
                .expressionAttributeValues(Map.of(":one", n(1)))
                .returnValues(ReturnValue.UPDATED_NEW)
                .build()).attributes();
        return Long.parseLong(attrs.get("seq").n());
    }

    @Override
    public void recordAttempt(String username, boolean success, String createdAt) {
        long id = nextAttemptId();
        client.putItem(PutItemRequest.builder()
                .tableName(table)
                .item(Map.of(
                        "pk", s("ATTEMPT#" + id),
                        "id", n(id),
                        "username", s(username),
                        "success", n(success ? 1 : 0),
                        "created_at", s(createdAt)))
                .build());
    }

    @Override
    public void createSession(String token, String username, String createdAt) {
        client.putItem(PutItemRequest.builder()
                .tableName(table)
                .item(Map.of(
                        "pk", s("SESSION#" + token),
                        "username", s(username),
                        "created_at", s(createdAt)))
                .build());
    }

    @Override
    public List<Map<String, Object>> attempts() {
        List<Map<String, Object>> result = new ArrayList<>();
        ScanRequest request = ScanRequest.builder()
                .tableName(table)
                .filterExpression("begins_with(pk, :p)")
                .expressionAttributeValues(Map.of(":p", s("ATTEMPT#")))
                .build();
        // scanPaginator recorre todas las páginas del Scan
        client.scanPaginator(request).items().forEach(item -> {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("id", Long.parseLong(item.get("id").n()));
            row.put("username", item.get("username").s());
            row.put("success", Integer.parseInt(item.get("success").n()));
            row.put("created_at", item.get("created_at").s());
            result.add(row);
        });
        result.sort(Comparator.comparingLong((Map<String, Object> r) -> (Long) r.get("id")).reversed());
        return result;
    }

    @Override
    public String describe() {
        return "dynamodb:" + table;
    }
}
