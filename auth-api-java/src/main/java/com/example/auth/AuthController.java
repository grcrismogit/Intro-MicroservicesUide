package com.example.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import jakarta.annotation.PostConstruct;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
public class AuthController {

    // Lo que llega en el JSON: {"username": "...", "password": "..."}
    record Credentials(String username, String password) {}

    // SQLite en local o DynamoDB en AWS, según DB_ENGINE (Spring inyecta el que corresponda)
    private final AuthStore store;
    private final String engine;

    public AuthController(AuthStore store, @Value("${app.db-engine}") String engine) {
        this.store = store;
        this.engine = engine;
    }

    // 1) Al arrancar: preparar la base y crear un usuario de prueba (admin / admin123)
    @PostConstruct
    void initDb() {
        store.init();
        store.createUser("admin", sha256("admin123")); // si ya existe, no hace nada
        System.out.println("Base de datos lista: " + store.describe());
    }

    // 2) Estado de la API
    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("service", "auth-api", "lang", "java", "engine", engine, "db", store.describe(), "status", "ok");
    }

    // 3) Registrar credenciales nuevas
    @PostMapping("/register")
    public ResponseEntity<Map<String, Object>> register(@RequestBody Credentials req) {
        if (req.username() == null || req.password() == null) {
            return ResponseEntity.status(400).body(Map.of("error", "username y password son requeridos"));
        }
        if (!store.createUser(req.username(), sha256(req.password()))) {
            return ResponseEntity.status(409).body(Map.of("error", "El usuario ya existe"));
        }
        return ResponseEntity.status(201).body(Map.of("message", "Usuario registrado", "username", req.username()));
    }

    // 4) Login: valida las credenciales y responde si son válidas o inválidas
    @PostMapping("/login")
    public ResponseEntity<Map<String, Object>> login(@RequestBody Credentials req) {
        if (req.username() == null || req.password() == null) {
            return ResponseEntity.status(400).body(Map.of("valid", false, "error", "username y password son requeridos"));
        }

        boolean valid = store.checkCredentials(req.username(), sha256(req.password()));
        String now = Instant.now().toString();
        store.recordAttempt(req.username(), valid, now);

        if (!valid) {
            return ResponseEntity.status(401).body(Map.of("valid", false, "message", "Credenciales inválidas"));
        }
        String token = UUID.randomUUID().toString();
        store.createSession(token, req.username(), now);
        return ResponseEntity.ok(Map.of("valid", true, "message", "Credenciales válidas", "token", token));
    }

    // 5) Historial de intentos de login
    @GetMapping("/login-attempts")
    public List<Map<String, Object>> attempts() {
        return store.attempts();
    }

    // Convierte la contraseña en un hash SHA-256 (nunca se guarda en texto plano)
    private static String sha256(String text) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(hash);
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }
}
