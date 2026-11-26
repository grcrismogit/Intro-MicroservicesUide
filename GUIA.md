# Guía completa: qué se hizo, cómo y por qué

Esta guía está escrita para alguien que **empieza desde cero**. Cuenta, en orden, todo lo que se hizo para construir este proyecto, explica cada archivo y cada comando, y al final te enseña a hacerlo tú y a subirlo a GitHub.

**Cómo leerla:**

- Las partes 1 a 3 son la teoría mínima. Léelas primero, aunque sea rápido.
- La parte 4 es la **bitácora**: lo que se hizo, paso a paso, con explicaciones.
- La parte 5 es la **receta** para hacerlo tú desde cero.
- La parte 6 explica cómo **subirlo a GitHub**.
- Las partes 7 a 10 son para la entrega: demo, checklist, errores y glosario.

> **Consejo:** abre el proyecto en VS Code y ten cada archivo abierto al lado mientras lees su explicación.

---

## Índice

1. [La idea general (con una analogía)](#1-la-idea-general-con-una-analogía)
2. [Conceptos que necesitas](#2-conceptos-que-necesitas)
3. [Los 6 principios del profe](#3-los-6-principios-del-profe)
4. [Bitácora: lo que se hizo, paso a paso](#4-bitácora-lo-que-se-hizo-paso-a-paso)
5. [Receta: cómo hacerlo tú desde cero](#5-receta-cómo-hacerlo-tú-desde-cero)
6. [Subir el proyecto a GitHub](#6-subir-el-proyecto-a-github)
7. [Guion para la demostración](#7-guion-para-la-demostración)
8. [Checklist del enunciado](#8-checklist-del-enunciado)
9. [Errores comunes](#9-errores-comunes)
10. [Glosario](#10-glosario)

---

## 1. La idea general (con una analogía)

Imagina un **centro comercial** con 4 locales:

- Cada local vende **una sola cosa**: uno atiende clientes (Users), otro revisa entradas (Auth), otro gestiona pedidos (Orders) y otro tiene productos (Products).
- Cada local tiene **su propio almacén**. Nadie entra al almacén del vecino.
- Cada local tiene **su propia puerta** con un número: 8000, 8001, 8002 y 8003.
- Si un local cierra, **los otros siguen abiertos**.
- El **administrador del centro comercial** abre y cierra todos los locales a la vez.

Traducido al proyecto:

| Centro comercial | Proyecto |
|---|---|
| Local | Microservicio (una API) |
| Lo que vende | Su única responsabilidad |
| Almacén | Su base de datos SQLite (un archivo `.db`) |
| Puerta con número | El puerto (8000, 8001, 8002, 8003) |
| El edificio del local | El contenedor Docker |
| Bodega externa que no se pierde si remodelan el local | El volumen de Docker |
| Administrador | Docker Compose |

```
                         Docker Compose
 ┌──────────────┬──────────────┬──────────────┬──────────────┐
 │  Users API   │   Auth API   │  Orders API  │ Products API │
 │ Python :8000 │  Java :8001  │   Go :8002   │   JS :8003   │
 │   users.db   │   auth.db    │  orders.db   │ products.db  │
 │  volumen 1   │  volumen 2   │  volumen 3   │  volumen 4   │
 └──────────────┴──────────────┴──────────────┴──────────────┘
```

---

## 2. Conceptos que necesitas

### 2.1 ¿Qué es una API?

Un programa que **espera peticiones** y **responde con datos**. No tiene pantalla: otros programas (o tú, con comandos) le hablan.

Una petición tiene:

- **Método**: qué quieres hacer.
- **URL**: a quién se lo pides. Por ejemplo `http://localhost:8000/users/1`.
  - `localhost` = tu propia computadora.
  - `8000` = el puerto (la "puerta").
  - `/users/1` = la ruta (el usuario con id 1).
- **Body** (opcional): los datos que envías, en JSON.

### 2.2 Los métodos HTTP y el CRUD

CRUD son las 4 operaciones básicas sobre datos:

| Letra | Significa | Método HTTP | Ejemplo |
|---|---|---|---|
| **C** | Create (crear) | `POST` | `POST /users` crea un usuario |
| **R** | Read (leer) | `GET` | `GET /users` lista, `GET /users/1` trae uno |
| **U** | Update (actualizar) | `PUT` (todo o parte) o `PATCH` (una parte) | `PUT /users/1` cambia el usuario 1 |
| **D** | Delete (eliminar) | `DELETE` | `DELETE /users/1` borra el usuario 1 |

### 2.3 ¿Qué es JSON?

El formato de texto con el que se envían y reciben los datos:

```json
{ "id": 1, "name": "Ana", "email": "ana@test.com" }
```

- `{ }` es un objeto, con pares `"clave": valor`.
- `[ ]` es una lista: `[ {...}, {...} ]`.

### 2.4 Códigos de respuesta HTTP

Cada respuesta trae un número que dice cómo fue:

| Código | Significa | Cuándo lo usamos |
|---|---|---|
| 200 | OK | Consulta, actualización o eliminación correcta |
| 201 | Created | Se creó algo nuevo |
| 400 | Bad Request | Faltan datos o están mal |
| 401 | Unauthorized | Credenciales inválidas en el login |
| 404 | Not Found | Ese id no existe |
| 409 | Conflict | Ya existe (email o usuario repetido) |
| 422 | Unprocessable | FastAPI lo responde solo si el JSON no tiene la forma esperada |
| 500 | Server Error | Un error del programa. **No debería pasar nunca** |

### 2.5 ¿Qué es SQLite?

Una base de datos que vive en **un solo archivo** (por ejemplo `users.db`).

- No hay que instalar un servidor de base de datos aparte.
- Se habla con ella en **SQL**:
  - `CREATE TABLE` crea una tabla (como una hoja de Excel con columnas fijas).
  - `INSERT` agrega una fila.
  - `SELECT` lee filas.
  - `UPDATE` cambia filas.
  - `DELETE` borra filas.

Ejemplo:

```sql
CREATE TABLE IF NOT EXISTS users (
    id    INTEGER PRIMARY KEY AUTOINCREMENT,  -- número único que se pone solo
    name  TEXT NOT NULL,                      -- texto obligatorio
    email TEXT NOT NULL UNIQUE                -- texto obligatorio y no repetible
);
INSERT INTO users (name, email) VALUES ('Ana', 'ana@test.com');
SELECT * FROM users WHERE id = 1;
```

`IF NOT EXISTS` significa "créala solo si no existe". Gracias a eso, al reiniciar la API **no se borran los datos**.

### 2.6 ¿Qué es Docker?

Docker empaqueta tu programa **con todo lo que necesita** (sistema operativo mínimo, lenguaje, librerías) para que funcione igual en cualquier computadora.

| Palabra | Qué es | Analogía |
|---|---|---|
| **Dockerfile** | Archivo de texto con las instrucciones para construir la imagen | La receta |
| **Imagen** | El paquete ya construido. No cambia | El pastel congelado |
| **Contenedor** | Una imagen en ejecución. Se puede borrar y crear de nuevo | El pastel servido en la mesa |
| **Volumen** | Carpeta que Docker guarda fuera del contenedor | Un táper en la nevera: si tiras el plato, la comida sigue ahí |
| **Puerto publicado** (`8000:8000`) | Conecta un puerto de tu PC con uno del contenedor | Un timbre en la calle que suena dentro del local |

### 2.7 ¿Qué es Docker Compose?

Un archivo `docker-compose.yml` donde describes **varios contenedores**. Con un solo comando los construyes y levantas todos:

```powershell
docker compose up -d --build
```

---

## 3. Los 6 principios del profe

| Principio | Qué significa (fácil) | Cómo se cumple aquí | Cómo lo demuestras |
|---|---|---|---|
| **Decentralized** | No hay un "centro" que lo controle todo. Cada servicio es dueño de sus datos y elige su tecnología. | 4 bases de datos separadas, 4 volúmenes separados. Cada API eligió su framework y su librería de SQLite. | `docker volume ls` muestra 4 volúmenes. `docker compose exec users-api ls /data` muestra solo `users.db`. |
| **Polyglot** | "Muchos idiomas": cada servicio puede usar un lenguaje distinto. | Python, Java, Go y JavaScript. | Cada carpeta tiene un lenguaje y su propio archivo de dependencias. |
| **Independent** | Cada servicio se construye, se inicia, se detiene y falla **por separado**. | No hay `depends_on` en el compose. Ninguna API llama a otra. Cada una tiene su imagen y su contenedor. | `docker compose stop orders-api`: las otras 3 siguen respondiendo. |
| **Do one thing well** | Cada servicio hace **una sola cosa** y la hace bien. | Users = usuarios, Auth = login, Orders = pedidos, Products = productos. Cada uno es un solo archivo de código. | Cada README de servicio dice "Hace una sola cosa: ...". |
| **Black box** | "Caja negra": desde fuera solo ves **qué entra y qué sale** (rutas y JSON), no cómo funciona por dentro. | Solo se accede por HTTP + JSON. La contraseña nunca sale en las respuestas. Podrías reescribir una API en otro lenguaje sin que nadie lo note. | El README de cada servicio documenta solo su contrato. Todas tienen `GET /health`. |
| **You build it, you run it** | Quien construye el servicio también lo empaqueta, lo ejecuta y lo vigila. | Cada carpeta trae código, dependencias, Dockerfile y un README con cómo construirla y correrla sola, además de `/health` y logs. | `cd users-api-python`, luego `docker build -t users-api .` y `docker run -p 8000:8000 users-api`. |

---

## 4. Bitácora: lo que se hizo, paso a paso

Aquí está, en orden, todo lo que se hizo para construir el proyecto: qué, cómo y por qué.

### Paso 1: leer el enunciado y tomar decisiones

Antes de escribir código se decidió qué herramienta usar en cada API, buscando siempre **la opción más simple**:

| API | Lenguaje | Framework (ayuda a crear la API) | Librería de SQLite | ¿Por qué esa? |
|---|---|---|---|---|
| Users | Python | **FastAPI** | `sqlite3` (viene con Python) | Muy poco código y genera documentación automática en `/docs`. |
| Auth | Java | **Spring Boot** | `sqlite-jdbc` + `JdbcTemplate` | Es el estándar en Java. `JdbcTemplate` permite escribir SQL directo, sin configuración compleja. |
| Orders | Go | Ninguno (`net/http`, que viene con Go) | `modernc.org/sqlite` | Desde Go 1.22 el enrutador incluido soporta `GET /orders/{id}`. El driver está escrito en Go puro, así que no hace falta compilar código C. |
| Products | JavaScript | **Express** | `better-sqlite3` | Express es el framework más conocido de Node. `better-sqlite3` es simple y no usa callbacks. |

Otras decisiones:

- Cada API guarda su base de datos en la carpeta **`/data`** dentro del contenedor, y ahí se monta el volumen.
- La ruta del archivo se pasa con una **variable de entorno** llamada `DB_PATH`. Así el mismo código funciona en tu PC (`users.db` en la carpeta actual) y en Docker (`/data/users.db`).
- Todas tienen **`GET /health`** para comprobar que están vivas.
- Las contraseñas se guardan como **hash SHA-256**, nunca en texto plano. Un hash es como una "huella digital" del texto: no se puede volver atrás, pero si la contraseña es la misma, la huella también.

### Paso 2: crear la estructura de carpetas

```powershell
mkdir mi-proyecto
cd mi-proyecto
mkdir users-api-python, auth-api-java, orders-api-go, products-api-js
```

Resultado final:

```
mi-proyecto/
├── docker-compose.yml          ← levanta los 4 servicios
├── README.md                   ← instrucciones generales
├── GUIA.md                     ← esta guía
├── .gitignore                  ← archivos que Git no debe subir
├── users-api-python/
│   ├── main.py                 ← código
│   ├── requirements.txt        ← dependencias
│   ├── Dockerfile
│   └── README.md
├── auth-api-java/
│   ├── pom.xml                 ← dependencias (Maven)
│   ├── Dockerfile
│   ├── README.md
│   └── src/main/
│       ├── java/com/example/auth/
│       │   ├── AuthApplication.java
│       │   └── AuthController.java
│       └── resources/application.properties
├── orders-api-go/
│   ├── main.go
│   ├── go.mod                  ← dependencias
│   ├── Dockerfile
│   └── README.md
└── products-api-js/
    ├── index.js
    ├── package.json            ← dependencias
    ├── Dockerfile
    └── README.md
```

**¿Por qué una carpeta por servicio?** Porque cada carpeta es un proyecto completo y separado (principio *independent*). Podrías copiar una sola carpeta a otra computadora y funcionaría sola.

---

### Paso 3: Users API en Python

#### 3.1 `requirements.txt`: las dependencias

```
fastapi==0.115.5
uvicorn[standard]==0.32.1
```

- **fastapi**: el framework para crear la API.
- **uvicorn**: el servidor que ejecuta la API y escucha en el puerto.
- `==0.115.5` fija la versión exacta, para que siempre se instale la misma y no haya sorpresas.
- SQLite **no aparece** porque `sqlite3` viene incluido en Python.

#### 3.2 `main.py`: el código, bloque por bloque

**Bloque 1: importaciones y configuración**

```python
import hashlib, os, sqlite3
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

DB_PATH = os.getenv("DB_PATH", "users.db")
```

- `import` trae herramientas: `hashlib` (hash), `os` (variables de entorno, carpetas) y `sqlite3` (base de datos).
- `os.getenv("DB_PATH", "users.db")` lee la variable de entorno `DB_PATH`. Si no existe, usa `users.db`. En Docker vale `/data/users.db`.

**Bloque 2: conectarse a la base de datos**

```python
@contextmanager
def get_db():
    conn = sqlite3.connect(DB_PATH)   # abre (o crea) el archivo .db
    conn.row_factory = sqlite3.Row    # filas como diccionario: fila["name"]
    try:
        yield conn                    # aquí se usa la conexión
        conn.commit()                 # guarda los cambios
    finally:
        conn.close()                  # cierra siempre, aunque haya error
```

Se usa así: `with get_db() as db: ...`. Al salir del `with`, guarda y cierra solo.

**Bloque 3: crear la tabla**

```python
def init_db():
    os.makedirs(os.path.dirname(DB_PATH) or ".", exist_ok=True)  # crea la carpeta si no existe
    with get_db() as db:
        db.execute("""CREATE TABLE IF NOT EXISTS users (
            id            INTEGER PRIMARY KEY AUTOINCREMENT,
            name          TEXT NOT NULL,
            email         TEXT NOT NULL UNIQUE,
            password_hash TEXT NOT NULL,
            created_at    TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        )""")
```

- `email ... UNIQUE` impide que haya dos usuarios con el mismo correo.
- `DEFAULT CURRENT_TIMESTAMP` pone la fecha y hora de creación automáticamente.

**Bloque 4: hash de la contraseña**

```python
def hash_password(password: str) -> str:
    return hashlib.sha256(password.encode()).hexdigest()
```

`"1234"` se convierte en `"03ac6742..."`. Se guarda solo eso.

**Bloque 5: ejecutar `init_db()` al arrancar y crear la app**

```python
@asynccontextmanager
async def lifespan(app):
    init_db()   # se ejecuta una vez, al arrancar
    yield       # aquí la API está funcionando

app = FastAPI(title="Users API (Python + SQLite)", lifespan=lifespan)
```

**Bloque 6: modelos, es decir, la forma del JSON que se espera**

```python
class UserCreate(BaseModel):
    name: str
    email: str
    password: str

class UserUpdate(BaseModel):
    name: Optional[str] = None      # Optional = puede no venir
    email: Optional[str] = None
    password: Optional[str] = None
```

Si alguien hace `POST /users` sin `email`, FastAPI responde 422 solo, sin que escribamos nada.

**Bloque 7: las rutas (endpoints)**

```python
COLUMNS = "id, name, email, created_at"   # NO incluye password_hash → caja negra

@app.post("/users", status_code=201)       # cuando llegue un POST a /users...
def create_user(user: UserCreate):         # ...FastAPI convierte el JSON en "user"
    with get_db() as db:
        try:
            cur = db.execute(
                "INSERT INTO users (name, email, password_hash) VALUES (?, ?, ?)",
                (user.name, user.email, hash_password(user.password)),
            )
        except sqlite3.IntegrityError:     # el email ya existía (UNIQUE)
            raise HTTPException(409, "El email ya está registrado")
        row = db.execute(f"SELECT {COLUMNS} FROM users WHERE id = ?", (cur.lastrowid,)).fetchone()
    return dict(row)                       # FastAPI lo convierte en JSON
```

- `@app.post("/users")` es un **decorador**: conecta la ruta con la función.
- Los `?` son **parámetros**. Nunca se pega el texto del usuario dentro del SQL, porque eso permitiría la **inyección SQL** (un ataque).
- `cur.lastrowid` es el id que SQLite acaba de asignar.

Las demás rutas siguen el mismo patrón:

| Función | Ruta | SQL |
|---|---|---|
| `list_users` | `GET /users` | `SELECT ... ORDER BY id` |
| `get_user` | `GET /users/{user_id}` | `SELECT ... WHERE id = ?` (404 si no hay fila) |
| `update_user` | `PUT /users/{user_id}` | `UPDATE users SET ... WHERE id = ?`, solo con los campos que llegaron |
| `delete_user` | `DELETE /users/{user_id}` | `DELETE FROM users WHERE id = ?` |

#### 3.3 `Dockerfile` de Python, línea por línea

```dockerfile
FROM python:3.12-slim
```
**Imagen base**: un Linux pequeño con Python 3.12 ya instalado.

```dockerfile
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DB_PATH=/data/users.db
```
**Variables de entorno**:
- `PYTHONDONTWRITEBYTECODE=1`: no crea archivos `.pyc`.
- `PYTHONUNBUFFERED=1`: los `print` salen enseguida en los logs.
- `DB_PATH=/data/users.db`: dónde se guarda la base de datos.

```dockerfile
WORKDIR /app
```
Crea la carpeta `/app` y "entra" en ella. Los comandos siguientes se ejecutan ahí.

```dockerfile
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
```
**Instala las dependencias.** Primero se copia **solo** `requirements.txt`. Docker guarda cada paso en caché: si después cambias `main.py`, no vuelve a instalar todo.

```dockerfile
COPY main.py .
```
**Copia el código.**

```dockerfile
RUN mkdir -p /data
VOLUME ["/data"]
```
**Configuración de SQLite**: crea la carpeta de la base de datos y la marca como volumen.

```dockerfile
EXPOSE 8000
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
```
- **Puerto**: `EXPOSE` documenta en qué puerto escucha la API.
- **Comando de arranque**: `uvicorn main:app` significa "en el archivo `main.py`, ejecuta la variable `app`".
- `--host 0.0.0.0` acepta conexiones desde fuera del contenedor. Sin esto, no podrías entrar desde tu PC.

---

### Paso 4: Auth API en Java

#### 4.1 ¿Por qué hay tantas carpetas (`src/main/java/com/example/auth`)?

Es la estructura obligatoria de **Maven**, la herramienta que compila Java y descarga dependencias:

- `src/main/java/` contiene el código Java.
- `com/example/auth/` es el **paquete**, como un "apellido" para las clases. Debe coincidir con la línea `package com.example.auth;`.
- `src/main/resources/` contiene la configuración (`application.properties`).

#### 4.2 `pom.xml`: las dependencias

Las partes importantes:

```xml
<parent>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-parent</artifactId>
    <version>3.3.5</version>
</parent>
```
Hereda la configuración de Spring Boot 3.3.5, así no hay que poner las versiones de cada librería.

```xml
<properties>
    <java.version>21</java.version>
</properties>
```
Usa Java 21.

```xml
<dependency> spring-boot-starter-web </dependency>   <!-- para crear la API REST -->
<dependency> spring-boot-starter-jdbc </dependency>  <!-- para ejecutar SQL (JdbcTemplate) -->
<dependency> sqlite-jdbc 3.47.0.0 </dependency>      <!-- el driver que habla con SQLite -->
```

```xml
<finalName>auth-api</finalName>
```
Hace que el archivo compilado se llame `auth-api.jar`.

#### 4.3 `application.properties`: la configuración

```properties
server.port=8001
spring.datasource.url=jdbc:sqlite:${DB_PATH:auth.db}
spring.datasource.driver-class-name=org.sqlite.JDBC
spring.datasource.hikari.maximum-pool-size=1
```

- `server.port=8001`: el puerto.
- `jdbc:sqlite:${DB_PATH:auth.db}`: dónde está la base de datos. `${DB_PATH:auth.db}` significa "usa la variable `DB_PATH`, y si no existe, `auth.db`".
- `driver-class-name`: qué driver usar.
- `maximum-pool-size=1`: usa una sola conexión. SQLite solo permite un escritor a la vez, y así se evitan bloqueos.

Con esto, Spring Boot crea solo un objeto `JdbcTemplate` ya conectado a `auth.db`.

#### 4.4 `AuthApplication.java`: el punto de entrada

```java
@SpringBootApplication
public class AuthApplication {
    public static void main(String[] args) {
        SpringApplication.run(AuthApplication.class, args);
    }
}
```

`main` es donde empieza todo programa Java. `@SpringBootApplication` le dice a Spring que busque las clases del paquete (como `AuthController`) y las active.

#### 4.5 `AuthController.java`: la lógica, bloque por bloque

**Bloque 1: la clase y la conexión**

```java
@RestController                 // esta clase responde peticiones HTTP con JSON
public class AuthController {

    record Credentials(String username, String password) {}   // forma del JSON de entrada

    private final JdbcTemplate db;

    public AuthController(JdbcTemplate db) {   // Spring "inyecta" la conexión aquí
        this.db = db;
    }
```

- Un `record` es una clase corta solo para datos. Spring convierte `{"username":"admin","password":"admin123"}` en un `Credentials`.
- **Inyección de dependencias**: no creamos la conexión nosotros. Spring nos la pasa en el constructor.

**Bloque 2: crear las tablas al arrancar**

```java
@PostConstruct      // se ejecuta una vez, justo al arrancar
void initDb() {
    db.execute("CREATE TABLE IF NOT EXISTS credentials (username TEXT PRIMARY KEY, password_hash TEXT NOT NULL)");
    db.execute("CREATE TABLE IF NOT EXISTS sessions (token TEXT PRIMARY KEY, username TEXT NOT NULL, created_at TEXT NOT NULL)");
    db.execute("CREATE TABLE IF NOT EXISTS login_attempts (...)");
    db.update("INSERT OR IGNORE INTO credentials (username, password_hash) VALUES (?, ?)", "admin", sha256("admin123"));
}
```

Son 3 tablas en `auth.db`:

| Tabla | Para qué |
|---|---|
| `credentials` | Usuario y hash de su contraseña |
| `sessions` | Un token por cada login correcto |
| `login_attempts` | Cada intento de login, con su resultado (1 = correcto, 0 = fallido) |

`INSERT OR IGNORE` crea `admin` solo si no existe, para que no falle al reiniciar.

**¿Por qué Auth no usa los usuarios de la Users API?** Porque cada servicio debe ser **independiente** y tener **sus propios datos**. Auth no puede leer `users.db`, así que guarda sus propias credenciales.

**Bloque 3: el login**

```java
@PostMapping("/login")
public ResponseEntity<Map<String, Object>> login(@RequestBody Credentials req) {
    // 1. ¿Faltan datos? → 400
    if (req.username() == null || req.password() == null) {
        return ResponseEntity.status(400).body(Map.of("valid", false, "error", "..."));
    }

    // 2. ¿Existe ese usuario con ese hash de contraseña?
    Integer matches = db.queryForObject(
        "SELECT COUNT(*) FROM credentials WHERE username = ? AND password_hash = ?",
        Integer.class, req.username(), sha256(req.password()));
    boolean valid = matches != null && matches == 1;

    // 3. Guardar el intento (correcto o no)
    db.update("INSERT INTO login_attempts (username, success, created_at) VALUES (?, ?, ?)", ...);

    // 4. Responder
    if (!valid) {
        return ResponseEntity.status(401).body(Map.of("valid", false, "message", "Credenciales inválidas"));
    }
    String token = UUID.randomUUID().toString();     // un código aleatorio único
    db.update("INSERT INTO sessions ...", token, ...);
    return ResponseEntity.ok(Map.of("valid", true, "message", "Credenciales válidas", "token", token));
}
```

- `@PostMapping("/login")`: cuando llegue un POST a `/login`, se ejecuta este método.
- `@RequestBody`: convierte el JSON recibido en `Credentials`.
- `ResponseEntity` permite elegir el código HTTP (200, 401...) y el cuerpo.
- `Map.of(...)` crea un mapa clave-valor, que Spring convierte en JSON.

**Bloque 4: el registro**

```java
@PostMapping("/register")
public ResponseEntity<Map<String, Object>> register(@RequestBody Credentials req) {
    // ¿faltan datos? → 400
    Integer exists = db.queryForObject("SELECT COUNT(*) FROM credentials WHERE username = ?", Integer.class, req.username());
    if (exists != null && exists > 0) {
        return ResponseEntity.status(409).body(Map.of("error", "El usuario ya existe"));
    }
    db.update("INSERT INTO credentials (username, password_hash) VALUES (?, ?)", req.username(), sha256(req.password()));
    return ResponseEntity.status(201).body(Map.of("message", "Usuario registrado", "username", req.username()));
}
```

Primero se pregunta si ya existe y, si no, se inserta. (En el paso 10 se cuenta por qué se hizo así.)

**Bloque 5: health, historial y hash**

- `GET /health` devuelve `{"service":"auth-api","status":"ok"}`.
- `GET /login-attempts` hace `SELECT * FROM login_attempts`.
- `sha256(text)` calcula el hash con `MessageDigest` de Java.

#### 4.6 `Dockerfile` de Java: multi-stage (dos etapas)

Java necesita **compilarse** antes de ejecutarse. Por eso hay 2 etapas:

```dockerfile
# ---------- Etapa 1: compilar ----------
FROM maven:3.9-eclipse-temurin-21 AS build
```
Imagen con Maven y Java 21 (grande, unos 500 MB). `AS build` le da un nombre a esta etapa.

```dockerfile
WORKDIR /build
COPY pom.xml .
RUN mvn -q dependency:go-offline
```
**Dependencias**: copia solo `pom.xml` y descarga las librerías. Queda en caché.

```dockerfile
COPY src ./src
RUN mvn -q package -DskipTests
```
**Código y compilación**: copia el código y crea `target/auth-api.jar`, un solo archivo con todo dentro.

```dockerfile
# ---------- Etapa 2: ejecutar ----------
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /build/target/auth-api.jar app.jar
```
Imagen nueva y más pequeña: solo el **JRE**, que ejecuta Java pero no compila. `COPY --from=build` trae el `.jar` de la etapa 1. Maven y el código fuente **no** quedan en la imagen final.

```dockerfile
ENV DB_PATH=/data/auth.db
RUN mkdir -p /data
VOLUME ["/data"]
EXPOSE 8001
ENTRYPOINT ["java", "-jar", "app.jar"]
```
La configuración de SQLite, el puerto y el comando de arranque.

---

### Paso 5: Orders API en Go

#### 5.1 `go.mod`: las dependencias

```
module orders-api
go 1.23
require modernc.org/sqlite v1.34.1
```

- `module orders-api`: el nombre del proyecto.
- `go 1.23`: la versión de Go.
- `require`: la única dependencia, el driver de SQLite.

Al compilar se genera `go.sum` (las "huellas" de las dependencias). En el Dockerfile lo crea `go mod tidy`.

#### 5.2 `main.go`, bloque por bloque

**Bloque 1: el tipo `Order`**

```go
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
```

Un `struct` agrupa datos. Lo que está entre comillas invertidas indica cómo se llama cada campo en el JSON.

```go
var validStatus = map[string]bool{"pendiente": true, "enviado": true, "entregado": true, "cancelado": true}
```

La lista de estados permitidos. `validStatus["volando"]` da `false`.

**Bloque 2: funciones de ayuda**

- `env(key, def)` lee una variable de entorno, con un valor por defecto.
- `writeJSON(w, status, v)` responde con un código HTTP y un JSON.
- `errorJSON(w, status, msg)` responde `{"error": "..."}`.
- `scanOrder(row)` copia las columnas de una fila de SQL a un `Order`.

**Bloque 3: un handler (la función de una ruta)**

```go
func createOrder(w http.ResponseWriter, r *http.Request) {
    var o Order
    // Leer el JSON del body y validar
    if err := json.NewDecoder(r.Body).Decode(&o); err != nil || o.Customer == "" || o.Product == "" || o.Quantity <= 0 {
        errorJSON(w, 400, "Se requiere customer, product, quantity > 0 y total")
        return
    }
    if o.Status == "" { o.Status = "pendiente" }      // estado por defecto
    now := time.Now().UTC().Format(time.RFC3339)      // fecha actual
    res, err := db.Exec("INSERT INTO orders (...) VALUES (?, ?, ?, ?, ?, ?, ?)", ...)
    ...
    id, _ := res.LastInsertId()
    writeJSON(w, 201, o)
}
```

- `w` sirve para escribir la respuesta; `r` es la petición que llegó.
- En Go los errores no "explotan": las funciones los devuelven (`err`) y uno los revisa con `if err != nil`.

Otros handlers:

| Handler | Ruta | Qué hace |
|---|---|---|
| `listOrders` | `GET /orders` | `SELECT` de todos y los recorre con `rows.Next()` |
| `getOrder` | `GET /orders/{id}` | `r.PathValue("id")` lee el id de la URL. Si no hay fila (`sql.ErrNoRows`) responde 404 |
| `updateStatus` | `PATCH /orders/{id}/status` | Valida el estado y hace `UPDATE`. Si `RowsAffected() == 0`, ese id no existía y responde 404 |
| `deleteOrder` | `DELETE /orders/{id}` | `DELETE`, con el mismo truco de `RowsAffected` |

**Bloque 4: `main()`, el arranque**

```go
func main() {
    dbPath := env("DB_PATH", "orders.db")
    port := env("PORT", "8002")

    os.MkdirAll(filepath.Dir(dbPath), 0o755)   // crea la carpeta si no existe
    db, err = sql.Open("sqlite", dbPath)       // abre/crea orders.db
    db.SetMaxOpenConns(1)                      // una conexión (SQLite)
    db.Exec(`CREATE TABLE IF NOT EXISTS orders (...)`)

    mux := http.NewServeMux()                  // el enrutador
    mux.HandleFunc("GET /health", ...)
    mux.HandleFunc("POST /orders", createOrder)
    mux.HandleFunc("GET /orders", listOrders)
    mux.HandleFunc("GET /orders/{id}", getOrder)
    mux.HandleFunc("PATCH /orders/{id}/status", updateStatus)
    mux.HandleFunc("DELETE /orders/{id}", deleteOrder)

    http.ListenAndServe(":"+port, mux)         // escuchar en el puerto
}
```

`import _ "modernc.org/sqlite"` (el guion bajo) carga el driver para que `sql.Open("sqlite", ...)` funcione, aunque no lo usemos por su nombre.

#### 5.3 `Dockerfile` de Go: multi-stage

```dockerfile
FROM golang:1.23-alpine AS build          # imagen con el compilador de Go
WORKDIR /src
COPY go.mod ./
COPY *.go ./
RUN go mod tidy && CGO_ENABLED=0 GOOS=linux go build -o /orders-api .
```

- `go mod tidy` descarga las dependencias y crea `go.sum`.
- `go build` compila **un solo archivo ejecutable** llamado `orders-api`.
- `CGO_ENABLED=0` hace que el ejecutable no dependa de librerías de C, así que corre en cualquier Linux.

```dockerfile
FROM alpine:3.20                          # Linux mínimo (unos 8 MB)
WORKDIR /app
COPY --from=build /orders-api .
ENV DB_PATH=/data/orders.db PORT=8002
RUN mkdir -p /data
VOLUME ["/data"]
EXPOSE 8002
ENTRYPOINT ["./orders-api"]
```

La imagen final solo tiene el ejecutable, y es muy pequeña.

---

### Paso 6: Products API en JavaScript

#### 6.1 `package.json`: las dependencias

```json
{
  "name": "products-api",
  "scripts": { "start": "node index.js" },
  "dependencies": {
    "better-sqlite3": "11.5.0",
    "express": "4.21.1"
  }
}
```

- `scripts.start` hace que `npm start` ejecute `node index.js`.
- `dependencies` son las librerías que `npm install` descarga.

#### 6.2 `index.js`, bloque por bloque

**Bloque 1: base de datos**

```js
const DB_PATH = process.env.DB_PATH || 'products.db';   // variable de entorno o valor por defecto
fs.mkdirSync(path.dirname(DB_PATH), { recursive: true }); // crea la carpeta
const db = new Database(DB_PATH);                          // abre/crea products.db
db.exec(`CREATE TABLE IF NOT EXISTS products (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT    NOT NULL,
    description TEXT    NOT NULL DEFAULT '',
    price       REAL    NOT NULL,
    stock       INTEGER NOT NULL DEFAULT 0,
    created_at  TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
)`);
```

`REAL` es un número con decimales (para el precio).

**Bloque 2: la app de Express**

```js
const app = express();
app.use(express.json());   // convierte el body JSON en un objeto (req.body)
```

**Bloque 3: rutas**

```js
app.post('/products', (req, res) => {
  const { name, description = '', price, stock = 0 } = req.body;   // saca los campos del JSON
  if (!name || typeof price !== 'number') {
    return res.status(400).json({ error: 'Se requiere name y price (número)' });
  }
  const info = db.prepare('INSERT INTO products (name, description, price, stock) VALUES (?, ?, ?, ?)')
                 .run(name, description, price, stock);
  res.status(201).json(findById.get(info.lastInsertRowid));
});
```

Los métodos de `better-sqlite3`:

| Método | Para qué |
|---|---|
| `db.prepare(SQL)` | Prepara una consulta con `?` |
| `.run(...)` | Ejecuta INSERT, UPDATE o DELETE. Devuelve `lastInsertRowid` y `changes` |
| `.get(...)` | Devuelve **una** fila (o `undefined`) |
| `.all()` | Devuelve **todas** las filas |

La actualización parcial:

```js
app.put('/products/:id', (req, res) => {
  const current = findById.get(req.params.id);          // :id de la URL → req.params.id
  if (!current) return res.status(404).json({ error: 'Producto no encontrado' });
  const updated = { ...current, ...req.body };          // mezcla lo viejo con lo nuevo
  db.prepare('UPDATE products SET name = ?, description = ?, price = ?, stock = ? WHERE id = ?')
    .run(updated.name, updated.description, updated.price, updated.stock, req.params.id);
  res.json(findById.get(req.params.id));
});
```

`{ ...current, ...req.body }` copia todo lo que había y encima pone lo que llegó. Si solo envías `{"stock": 8}`, cambia solo el stock.

**Bloque 4: arrancar**

```js
app.listen(PORT, () => console.log(`Products API escuchando en :${PORT}`));
```

#### 6.3 `Dockerfile` de JavaScript

```dockerfile
FROM node:20-slim                       # Linux pequeño con Node.js 20
ENV NODE_ENV=production DB_PATH=/data/products.db PORT=8003
WORKDIR /app
COPY package.json ./
RUN npm install --omit=dev              # instala solo las dependencias de producción
COPY index.js ./
RUN mkdir -p /data && chown node:node /data
VOLUME ["/data"]
USER node                               # no corre como administrador (más seguro)
EXPOSE 8003
CMD ["node", "index.js"]
```

- `node:20-slim` y no `alpine` porque `better-sqlite3` trae piezas ya compiladas para este tipo de Linux. Así no hay que compilar nada.
- `USER node` ejecuta la app con un usuario sin privilegios.
- `chown node:node /data` le da a ese usuario permiso para escribir en `/data`. Sin esto, no podría crear `products.db`.

---

### Paso 7: `docker-compose.yml`

Un servicio, explicado línea por línea (los 4 son iguales):

```yaml
services:                          # aquí van los contenedores
  users-api:                       # nombre del servicio
    build: ./users-api-python      # construir la imagen con el Dockerfile de esta carpeta
    container_name: users-api      # nombre fijo del contenedor
    ports:
      - "8000:8000"                # "puerto_en_tu_PC:puerto_en_el_contenedor"
    environment:
      DB_PATH: /data/users.db      # variable de entorno que lee la API
    volumes:
      - users_data:/data           # "volumen:carpeta_en_el_contenedor"
    restart: unless-stopped        # si se cae, Docker la levanta otra vez
```

Al final del archivo se declaran los volúmenes:

```yaml
volumes:
  users_data:
  auth_data:
  orders_data:
  products_data:
```

**Lo importante:**

- Cada servicio monta **solo su volumen**, y por eso nadie ve la base de datos de otro.
- **No hay `depends_on`**, así que ningún servicio necesita a otro para arrancar (principio *independent*).
- La indentación (los espacios) **importa** en YAML. Usa espacios, nunca tabulaciones.

---

### Paso 8: `.gitignore` y los README

**`.gitignore`** le dice a Git qué **no** subir al repositorio:

```
*.db            # bases de datos de pruebas locales (en Docker viven en volúmenes)
node_modules/   # librerías de Node (se reinstalan con npm install)
target/         # compilados de Java
__pycache__/    # compilados de Python
```

**README**:

- `README.md` (raíz): tabla de servicios, comandos y guion de pruebas.
- Un `README.md` en cada servicio con su contrato (rutas) y cómo construirlo y correrlo solo. Cubre los principios *black box* y *you build it, you run it*.

---

### Paso 9: construir y levantar todo

Con **Docker Desktop abierto**:

```powershell
docker compose up -d --build
```

| Parte | Significa |
|---|---|
| `docker compose` | Usa el archivo `docker-compose.yml` de la carpeta actual |
| `up` | Crea y arranca los contenedores |
| `-d` | "detached": en segundo plano, así la terminal queda libre |
| `--build` | Construye o reconstruye las imágenes antes |

Qué verás:

```
 Volume ..._users_data Created         ← crea los 4 volúmenes
 Network ..._default Created           ← crea una red interna
 Container users-api Started           ← arranca los 4 contenedores
 Container auth-api Started
 ...
```

La primera vez tarda varios minutos porque descarga las imágenes base y las dependencias (Maven es lo más lento). Las siguientes veces es rápido gracias a la caché.

Comprobar que están corriendo:

```powershell
docker compose ps
```

```
NAME           STATUS          PORTS
auth-api       Up 16 seconds   0.0.0.0:8001->8001/tcp
orders-api     Up 15 seconds   0.0.0.0:8002->8002/tcp
products-api   Up 15 seconds   0.0.0.0:8003->8003/tcp
users-api      Up 15 seconds   0.0.0.0:8000->8000/tcp
```

`Up` significa que está funcionando.

---

### Paso 10: probar cada API (y el error que apareció)

Se probaron **todas** las rutas de las 4 APIs. En PowerShell se usa `Invoke-RestMethod`:

```powershell
Invoke-RestMethod -Method Post -Uri http://localhost:8000/users -ContentType "application/json" -Body '{"name":"Ana","email":"ana@test.com","password":"1234"}'
```

| Parte | Significa |
|---|---|
| `-Method Post` | El método HTTP |
| `-Uri http://localhost:8000/users` | A dónde se envía |
| `-ContentType "application/json"` | Avisa que el body es JSON |
| `-Body '{...}'` | Los datos (con comillas simples por fuera) |

Resultados obtenidos:

| API | Prueba | Resultado |
|---|---|---|
| Users | crear, actualizar, consultar, eliminar, consultar uno borrado | 201, 200, 200, 200, 404 ✅ |
| Auth | login admin/admin123 | 200 `valid: true` + token ✅ |
| Auth | login con contraseña mala | 401 `valid: false` ✅ |
| Auth | registrar un usuario nuevo | 201 ✅ |
| Auth | registrar el **mismo** usuario otra vez | ❌ **500** (se esperaba 409) |
| Orders | crear, cambiar a "enviado", estado inválido, eliminar, consultar borrado | 201, 200, 400, 200, 404 ✅ |
| Products | crear, actualizar solo stock, eliminar, consultar borrado | 201, 200, 200, 404 ✅ |

**El error 500 y cómo se encontró y corrigió.** Esto es justo lo que hace un desarrollador real, así que vale la pena entenderlo:

1. **Ver los logs** del servicio que falló:
   ```powershell
   docker compose logs auth-api
   ```
2. En el log apareció:
   ```
   UncategorizedSQLException ... [SQLITE_CONSTRAINT_PRIMARYKEY] A PRIMARY KEY constraint failed
   ```
3. **Entenderlo**: SQLite rechazó el usuario repetido (bien), pero el código esperaba un error de tipo `DataIntegrityViolationException`. Spring no reconoce el error de SQLite con ese nombre, así que el `catch` no lo atrapaba y se convertía en un 500.
4. **La solución más simple**: en vez de intentar insertar y atrapar el error, **preguntar primero** si el usuario existe (`SELECT COUNT(*)`) y, si existe, responder 409.
5. **Reconstruir solo ese servicio** (los otros 3 siguieron funcionando: independencia):
   ```powershell
   docker compose up -d --build auth-api
   ```
6. **Probar de nuevo**: el usuario repetido dio 409 y uno nuevo dio 201 ✅.

---

### Paso 11: probar la persistencia y la independencia

**Persistencia** (que los datos no se pierden):

```powershell
docker compose down      # BORRA los 4 contenedores (los volúmenes se quedan)
docker volume ls         # los 4 volúmenes siguen ahí
docker compose up -d     # crea contenedores NUEVOS
Invoke-RestMethod http://localhost:8000/users   # ¡los datos siguen ahí!
```

Resultado: los usuarios, intentos de login, pedidos y productos creados antes seguían ahí ✅.

**Cada servicio con su propia base de datos:**

```powershell
docker compose exec users-api ls /data      # → users.db
docker compose exec auth-api ls /data       # → auth.db
docker compose exec orders-api ls /data     # → orders.db
docker compose exec products-api ls /data   # → products.db
```

`docker compose exec <servicio> <comando>` ejecuta un comando **dentro** del contenedor.

**Independencia:**

```powershell
docker compose stop orders-api
Invoke-RestMethod http://localhost:8000/health   # responde
Invoke-RestMethod http://localhost:8001/health   # responde
Invoke-RestMethod http://localhost:8003/health   # responde
docker compose start orders-api
```

Resultado: con Orders detenido, las otras 3 siguieron respondiendo ✅.

---

## 5. Receta: cómo hacerlo tú desde cero

Lista corta para replicarlo. Los detalles de cada punto están en la parte 4.

1. **Instala** Docker Desktop, VS Code y Git.
2. **Crea las carpetas** (paso 2).
3. **Para cada API**, en este orden:
   1. Archivo de dependencias (`requirements.txt`, `pom.xml`, `go.mod`, `package.json`).
   2. Código: leer `DB_PATH`, abrir SQLite, `CREATE TABLE IF NOT EXISTS`, rutas CRUD que responden JSON, `/health`, escuchar en el puerto.
   3. `Dockerfile`: imagen base, dependencias, copiar código, `/data`, `EXPOSE`, comando de arranque.
   4. `README.md` con sus rutas.
4. **Crea `docker-compose.yml`**: 4 servicios, 4 puertos, 4 volúmenes.
5. **Levanta**: `docker compose up -d --build`, luego `docker compose ps`.
6. **Prueba** cada ruta (guion en el README). Si algo falla, usa `docker compose logs <servicio>`.
7. **Prueba la persistencia**: `down`, `up` y consultar otra vez.
8. **Sube a GitHub** (parte 6).

> **Truco para aprender:** en vez de copiar, escribe tú cada archivo mirando este. Cambia algo pequeño (agrega un campo `phone` a usuarios) y mira qué pasa. Así se aprende de verdad.

---

## 6. Subir el proyecto a GitHub

### 6.1 Conceptos

- **Git**: un programa en tu PC que guarda el **historial** de cambios de tu proyecto.
- **Commit**: una "foto" del proyecto en un momento, con un mensaje.
- **Repositorio (repo)**: la carpeta del proyecto con su historial.
- **GitHub**: una página web donde se guarda una copia del repo en internet para compartirlo (por ejemplo, con el profe).
- **Push**: enviar tus commits de tu PC a GitHub.

### 6.2 Paso a paso

**1. Configura Git (solo la primera vez en tu PC):**

```powershell
git config --global user.name "Tu Nombre"
git config --global user.email "tu-correo@ejemplo.com"
```

**2. Crea el repositorio vacío en GitHub:**

1. Entra a https://github.com e inicia sesión (o crea una cuenta).
2. Arriba a la derecha, pulsa **+** y luego **New repository**.
3. En **Repository name** escribe, por ejemplo, `microservicios-sqlite-docker`.
4. Elige **Public** (si el profe debe verlo sin invitación) o **Private**.
5. **No marques** "Add a README", ni ".gitignore", ni "license". El proyecto ya los tiene.
6. Pulsa **Create repository** y copia la URL que aparece, del tipo `https://github.com/TU_USUARIO/microservicios-sqlite-docker.git`.

**3. En la carpeta del proyecto, abre PowerShell y ejecuta:**

```powershell
git init
```
Convierte la carpeta en un repositorio de Git (crea una carpeta oculta `.git`).

```powershell
git add .
```
Prepara **todos** los archivos para el commit. El `.` significa "todo lo de esta carpeta". Lo que está en `.gitignore` se excluye solo.

```powershell
git commit -m "Microservicios multilenguaje con SQLite y Docker"
```
Crea la "foto" con un mensaje que describe el cambio.

```powershell
git branch -M main
```
Llama `main` a la rama principal (el nombre que usa GitHub).

```powershell
git remote add origin https://github.com/TU_USUARIO/microservicios-sqlite-docker.git
```
Le dice a Git dónde está el repo en GitHub. `origin` es el apodo de esa dirección.

```powershell
git push -u origin main
```
Sube todo a GitHub. La primera vez se abre una ventana para iniciar sesión en GitHub. `-u` recuerda la conexión, así que las próximas veces basta con `git push`.

**4. Comprueba:** recarga la página del repo en GitHub. Deberías ver las 4 carpetas, `docker-compose.yml`, `README.md` y `GUIA.md`.

### 6.3 Cuando cambies algo después

```powershell
git add .
git commit -m "Describe aquí qué cambiaste"
git push
```

### 6.4 Cómo lo usará el profe (o tú en otra PC)

```powershell
git clone https://github.com/TU_USUARIO/microservicios-sqlite-docker.git
cd microservicios-sqlite-docker
docker compose up -d --build
```

`git clone` descarga el repo. Con Docker no necesita instalar Python, Java, Go ni Node.

---

## 7. Guion para la demostración

Antes de la demo, para empezar con las bases de datos vacías:

```powershell
docker compose down -v
```

Durante la demo:

1. **Levantar:** `docker compose up -d --build`, luego `docker compose ps` → 4 contenedores `Up`.
2. **Acceso por puertos:** los 4 `/health`:
   ```powershell
   Invoke-RestMethod http://localhost:8000/health
   Invoke-RestMethod http://localhost:8001/health
   Invoke-RestMethod http://localhost:8002/health
   Invoke-RestMethod http://localhost:8003/health
   ```
3. **Pruebas de endpoints:** crear, listar, actualizar y eliminar en Users, Orders y Products. En Auth: un login correcto y uno incorrecto (guion completo en el README). También puedes mostrar http://localhost:8000/docs.
4. **Volúmenes:** `docker volume ls` → 4 volúmenes.
5. **Persistencia:** `docker compose down`, luego `docker compose up -d`, y listar otra vez → los datos siguen.
6. **Cada uno con su base de datos:** `docker compose exec users-api ls /data`.
7. **Independencia:** `docker compose stop orders-api` → las otras siguen respondiendo. Luego `docker compose start orders-api`.
8. **Logs:** `docker compose logs auth-api`.
9. **Detener todo:** `docker compose down`.

---

## 8. Checklist del enunciado

| Requisito | ¿Dónde? | ✔ |
|---|---|---|
| Users API en Python: registrar, listar, consultar, actualizar, eliminar (:8000) | `users-api-python/main.py` | ✅ |
| Auth API en Java: login, validación, respuesta válida o inválida, health (:8001) | `auth-api-java/.../AuthController.java` | ✅ |
| Orders API en Go: crear, listar, consultar, actualizar estado, eliminar (:8002) | `orders-api-go/main.go` | ✅ |
| Products API en JavaScript: registrar, listar, consultar, actualizar, eliminar (:8003) | `products-api-js/index.js` | ✅ |
| Respuestas JSON | Las 4 | ✅ |
| SQLite propio: `users.db`, `auth.db`, `orders.db`, `products.db` | `DB_PATH` en cada servicio | ✅ |
| Tablas creadas automáticamente | `CREATE TABLE IF NOT EXISTS` | ✅ |
| Dockerfile por API: imagen base, dependencias, copia, puerto, comando, SQLite | Pasos 3.3, 4.6, 5.3 y 6.3 | ✅ |
| Archivos de dependencias | `requirements.txt`, `pom.xml`, `go.mod`, `package.json` | ✅ |
| docker-compose: 4 servicios, build, puertos, 4 volúmenes exclusivos | `docker-compose.yml` | ✅ |
| Persistencia al detener, eliminar o recrear | Probado en el paso 11 | ✅ |
| Estado y logs | `docker compose ps` / `docker compose logs` | ✅ |
| Sin comunicación entre APIs | Ninguna llama a otra | ✅ |
| README con instrucciones | `README.md` y uno por servicio | ✅ |
| Repositorio | Parte 6 | Lo haces tú |

---

## 9. Errores comunes

| Error | Causa | Solución |
|---|---|---|
| `failed to connect to the docker API` | Docker Desktop está apagado | Ábrelo y espera a que diga "Engine running". |
| `port is already allocated` | Otro programa usa ese puerto | Ciérralo, o cambia el número de la izquierda en `ports`, por ejemplo `"9000:8000"`. |
| La Auth API tarda la primera vez | Maven descarga sus dependencias | Es normal. Después usa la caché. |
| Los datos desaparecieron | Usaste `docker compose down -v` | `-v` borra los volúmenes. Usa `down` sin `-v`. |
| Cambié el código y no se nota | La imagen es vieja | `docker compose up -d --build`. |
| `Invoke-RestMethod` muestra un error rojo en un 401 o 404 | PowerShell trata esos códigos como error | Es la respuesta esperada. Para ver el JSON usa `curl.exe -s ...`. |
| Un servicio no aparece en `docker compose ps` | Falló al arrancar | `docker compose logs <servicio>` y lee el error. |
| `git push` pide usuario y contraseña | GitHub ya no acepta la contraseña normal | Usa la ventana de inicio de sesión que abre Git, o un "Personal Access Token". |
| `remote origin already exists` | Ya agregaste el remoto antes | `git remote set-url origin <URL>`. |

---

## 10. Glosario

| Término | Significado |
|---|---|
| **API REST** | Programa que responde peticiones HTTP con datos (normalmente JSON). |
| **Endpoint / ruta** | Una URL más un método concreto, por ejemplo `GET /users/1`. |
| **Framework** | Librería que te da la estructura para no empezar de cero (FastAPI, Spring Boot, Express). |
| **Dependencia** | Librería externa que tu proyecto necesita. |
| **Variable de entorno** | Un valor de configuración que se pasa al programa desde fuera (`DB_PATH`). |
| **Hash** | "Huella" de un texto que no se puede revertir. Se usa para guardar contraseñas. |
| **Inyección SQL** | Ataque que mete código SQL en un dato. Se evita con parámetros `?`. |
| **Imagen / contenedor** | Paquete construido / ese paquete en ejecución. |
| **Volumen** | Almacenamiento de Docker que sobrevive a los contenedores. |
| **Multi-stage** | Dockerfile con varias etapas: compilar en una y ejecutar en otra más pequeña. |
| **Puerto** | Número que identifica a qué programa va una conexión en una computadora. |
| **localhost** | Tu propia computadora. |
| **Log** | Mensajes que el programa escribe mientras funciona. Se ven con `docker compose logs`. |
| **Commit / push / clone** | Foto del proyecto / subirla a GitHub / descargar un repo. |
