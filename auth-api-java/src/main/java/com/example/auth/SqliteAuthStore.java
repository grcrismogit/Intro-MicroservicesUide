package com.example.auth;

import java.io.File;
import java.util.List;
import java.util.Map;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.stereotype.Component;

/** Motor local: archivo SQLite (auth.db). Se activa con DB_ENGINE=sqlite (o sin definir). */
@Component
@ConditionalOnProperty(name = "app.db-engine", havingValue = "sqlite", matchIfMissing = true)
public class SqliteAuthStore implements AuthStore {

    private final String path;
    private final JdbcTemplate db;

    public SqliteAuthStore(@Value("${app.sqlite.path}") String path) {
        this.path = path;
        File parent = new File(path).getAbsoluteFile().getParentFile();
        if (parent != null) {
            parent.mkdirs();
        }
        DriverManagerDataSource ds = new DriverManagerDataSource("jdbc:sqlite:" + path);
        ds.setDriverClassName("org.sqlite.JDBC");
        this.db = new JdbcTemplate(ds);
    }

    @Override
    public void init() {
        db.execute("CREATE TABLE IF NOT EXISTS credentials (username TEXT PRIMARY KEY, password_hash TEXT NOT NULL)");
        db.execute("CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, username TEXT NOT NULL, created_at TEXT NOT NULL)");
        db.execute("CREATE TABLE IF NOT EXISTS login_attempts (id INTEGER PRIMARY KEY AUTOINCREMENT, "
                + "username TEXT NOT NULL, success INTEGER NOT NULL, created_at TEXT NOT NULL)");
    }

    @Override
    public boolean createUser(String username, String passwordHash) {
        // INSERT OR IGNORE: si el usuario ya existe no inserta nada y devuelve 0 filas
        return db.update("INSERT OR IGNORE INTO credentials (username, password_hash) VALUES (?, ?)",
                username, passwordHash) == 1;
    }

    @Override
    public boolean checkCredentials(String username, String passwordHash) {
        Integer matches = db.queryForObject(
                "SELECT COUNT(*) FROM credentials WHERE username = ? AND password_hash = ?",
                Integer.class, username, passwordHash);
        return matches != null && matches == 1;
    }

    @Override
    public void recordAttempt(String username, boolean success, String createdAt) {
        db.update("INSERT INTO login_attempts (username, success, created_at) VALUES (?, ?, ?)",
                username, success ? 1 : 0, createdAt);
    }

    @Override
    public void createSession(String token, String username, String createdAt) {
        db.update("INSERT INTO sessions (token, username, created_at) VALUES (?, ?, ?)", token, username, createdAt);
    }

    @Override
    public List<Map<String, Object>> attempts() {
        return db.queryForList("SELECT id, username, success, created_at FROM login_attempts ORDER BY id DESC");
    }

    @Override
    public String describe() {
        return "sqlite:" + path;
    }
}
