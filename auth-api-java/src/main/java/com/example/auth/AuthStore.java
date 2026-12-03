package com.example.auth;

import java.util.List;
import java.util.Map;

/**
 * Capa de datos de la Auth API.
 *
 * Una sola API, dos motores. La variable de entorno DB_ENGINE decide cuál se usa:
 *   DB_ENGINE=sqlite   (por defecto) -> SqliteAuthStore (archivo auth.db, local / Docker Compose)
 *   DB_ENGINE=dynamodb               -> DynamoAuthStore (tabla auth_table, AWS / Fargate)
 *
 * El controlador solo conoce esta interfaz.
 */
public interface AuthStore {

    /** Prepara el almacenamiento (crear tablas en SQLite / verificar la tabla en DynamoDB). */
    void init();

    /** Registra credenciales. Devuelve false si el usuario ya existía. */
    boolean createUser(String username, String passwordHash);

    /** true si existe el usuario con ese hash de contraseña. */
    boolean checkCredentials(String username, String passwordHash);

    void recordAttempt(String username, boolean success, String createdAt);

    void createSession(String token, String username, String createdAt);

    /** Intentos de login, del más reciente al más antiguo: {id, username, success, created_at}. */
    List<Map<String, Object>> attempts();

    String describe();
}
