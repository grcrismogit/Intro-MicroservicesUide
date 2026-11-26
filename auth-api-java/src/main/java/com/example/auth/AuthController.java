package com.example.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import jakarta.annotation.PostConstruct;

import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;

@RestController
public class AuthController {

    // Lo que llega en el JSON: {"username": "...", "password": "..."}
    record Credentials(String username, String password) {}

    private final JdbcTemplate db; // Spring lo conecta solo a auth.db (ver application.properties)

    public AuthController(JdbcTemplate db) {
        this.db = db;
    }

    // 1) Al arrancar: crear las tablas y un usuario de prueba (admin / admin123)
    @PostConstruct
    void initDb() {
        db.execute("CREATE TABLE IF NOT EXISTS credentials (username TEXT PRIMARY KEY, password_hash TEXT NOT NULL)");
        db.execute("CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, username TEXT NOT NULL, created_at TEXT NOT NULL)");
        db.execute("CREATE TABLE IF NOT EXISTS login_attempts (id INTEGER PRIMARY KEY AUTOINCREMENT, "
                + "username TEXT NOT NULL, success INTEGER NOT NULL, created_at TEXT NOT NULL)");
        db.update("INSERT OR IGNORE INTO credentials (username, password_hash) VALUES (?, ?)", "admin", sha256("admin123"));
    }

    // 2) Estado de la API
    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("service", "auth-api", "lang", "java", "status", "ok");
    }

    // 3) Registrar credenciales nuevas
    @PostMapping("/register")
    public ResponseEntity<Map<String, Object>> register(@RequestBody Credentials req) {
        if (req.username() == null || req.password() == null) {
            return ResponseEntity.status(400).body(Map.of("error", "username y password son requeridos"));
        }
        Integer exists = db.queryForObject("SELECT COUNT(*) FROM credentials WHERE username = ?", Integer.class, req.username());
        if (exists != null && exists > 0) {
            return ResponseEntity.status(409).body(Map.of("error", "El usuario ya existe"));
        }
        db.update("INSERT INTO credentials (username, password_hash) VALUES (?, ?)", req.username(), sha256(req.password()));
        return ResponseEntity.status(201).body(Map.of("message", "Usuario registrado", "username", req.username()));
    }

    // 4) Login: valida las credenciales y responde si son válidas o inválidas
    @PostMapping("/login")
    public ResponseEntity<Map<String, Object>> login(@RequestBody Credentials req) {
        if (req.username() == null || req.password() == null) {
            return ResponseEntity.status(400).body(Map.of("valid", false, "error", "username y password son requeridos"));
        }

        Integer matches = db.queryForObject(
                "SELECT COUNT(*) FROM credentials WHERE username = ? AND password_hash = ?",
                Integer.class, req.username(), sha256(req.password()));
        boolean valid = matches != null && matches == 1;

        String now = Instant.now().toString();
        db.update("INSERT INTO login_attempts (username, success, created_at) VALUES (?, ?, ?)",
                req.username(), valid ? 1 : 0, now);

        if (!valid) {
            return ResponseEntity.status(401).body(Map.of("valid", false, "message", "Credenciales inválidas"));
        }
        String token = UUID.randomUUID().toString();
        db.update("INSERT INTO sessions (token, username, created_at) VALUES (?, ?, ?)", token, req.username(), now);
        return ResponseEntity.ok(Map.of("valid", true, "message", "Credenciales válidas", "token", token));
    }

    // 5) Historial de intentos de login guardados en auth.db
    @GetMapping("/login-attempts")
    public List<Map<String, Object>> attempts() {
        return db.queryForList("SELECT * FROM login_attempts ORDER BY id DESC");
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
