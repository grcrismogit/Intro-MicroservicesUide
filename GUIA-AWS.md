# Guía: desplegar los 4 microservicios en AWS (ECR + ECS Fargate + DynamoDB)

Esta guía sigue el orden del enunciado. Cada paso dice qué ejecutar, qué revisar en la consola de AWS y qué mostrar en el video.

## 0. Preparación (una sola vez)

1. **Docker Desktop** abierto.
2. **AWS CLI v2**: instálalo desde https://aws.amazon.com/cli/ y comprueba con `aws --version`.
3. **Credenciales**:
   - Cuenta propia: `aws configure` (Access Key, Secret, región `us-east-1`, formato `json`). Usa un usuario IAM con permisos de administrador, no la cuenta raíz.
   - **AWS Academy Learner Lab**: inicia el lab, abre *AWS Details → AWS CLI: Show* y pega todo en `%USERPROFILE%\.aws\credentials`. Después abre `aws/_comun.ps1` y cambia `$UseLabRole = $false` por `$true`. Las credenciales caducan al cerrar el lab: vuelve a copiarlas cada vez.
4. Comprueba la conexión: `aws sts get-caller-identity`
5. En cada ventana nueva de PowerShell, desde la carpeta del proyecto:
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   ```

### Alternativa: todo desde AWS CloudShell (sin instalar nada)

En la consola de AWS abre CloudShell (región us-east-1), sube el zip del proyecto con *Acciones → Cargar archivo* y ejecuta:

```bash
unzip -oq Microservicios-AWS-Fargate-DynamoDB.zip && cd Intro-MicroservicesUide-main
pwsh ./aws/desplegar-todo.ps1
pwsh ./aws/06-probar.ps1
```

CloudShell ya trae AWS CLI, Docker y PowerShell, y usa las credenciales de tu sesión.

## 1. Ejecución local con Docker Compose (Parte 1)

```powershell
docker compose up -d --build
docker compose ps
docker volume ls
.\aws\06-probar.ps1 -Local
docker compose down; docker compose up -d     # recrear contenedores
.\aws\06-probar.ps1 -Local -SoloLeer          # los datos siguen (volúmenes)
```

En `/health` cada API responde `"engine": "sqlite"`. Ese es el punto de partida de la transición a la nube.

## 2. Bases de datos en DynamoDB (Parte 4)

```powershell
.\aws\01-dynamodb.ps1
```

Crea `users_table`, `auth_table`, `orders_table` y `products_table` en modo bajo demanda.

**Consola:** DynamoDB → Tablas. Abre una y muestra la clave de partición (`id` Number, o `pk` String en `auth_table`).

## 3. Imágenes en ECR (Parte 2)

```powershell
.\aws\02-ecr.ps1
```

El script hace lo que pide el enunciado, en orden:
1. Crea un repositorio ECR por microservicio.
2. Se autentica: `aws ecr get-login-password | docker login --username AWS --password-stdin <cuenta>.dkr.ecr.us-east-1.amazonaws.com`
3. Construye cada imagen (`docker build`), la etiqueta (`docker tag`) y la sube (`docker push`).
4. Lista las imágenes subidas.

La primera vez tarda (la de Java descarga Maven). Si cambias el código de una sola API: `.\aws\02-ecr.ps1 -Solo orders-api` y luego `.\aws\04-ecs.ps1`.

**Consola:** ECR → Repositorios privados. Abre uno y muestra la imagen `latest`.

## 4. Roles IAM (Partes 3 y 4)

```powershell
.\aws\03-iam.ps1
```

- `ecsTaskExecutionRole`: ECS lo usa para descargar la imagen de ECR y escribir los logs.
- `users-api-task-role`, `auth-api-task-role`, `orders-api-task-role`, `products-api-task-role`: los usa el código. Cada uno tiene una política que permite `GetItem`, `PutItem`, `UpdateItem`, `DeleteItem`, `Scan`, `Query` y `DescribeTable` **solo sobre su tabla** (ver `aws/iam/dynamodb-table-policy.json`).

Con AWS Academy este paso no crea nada: todas las tareas usan `LabRole`. Explícalo en el video si es tu caso.

**Consola:** IAM → Roles → `orders-api-task-role` → Permisos. Muestra que el recurso es solo `table/orders_table`.

## 5. Clúster, task definitions y servicios Fargate (Parte 3)

```powershell
.\aws\04-ecs.ps1
```

1. Crea el clúster `microservicios-cluster`.
2. Crea los grupos de logs `/ecs/<servicio>` en CloudWatch.
3. Crea el grupo de seguridad `microservicios-sg` con entrada TCP 8000-8003 desde internet, en la VPC por defecto.
4. Registra las 4 definiciones de tarea a partir de `aws/task-definitions/*.json`. Ahí están la imagen de ECR, el puerto, los roles, los logs y las **variables de entorno**:
   ```json
   "environment": [
     { "name": "DB_ENGINE",      "value": "dynamodb" },
     { "name": "DYNAMODB_TABLE", "value": "users_table" },
     { "name": "AWS_REGION",     "value": "us-east-1" }
   ]
   ```
5. Crea los 4 servicios con `launch-type FARGATE`, 1 tarea cada uno, con IP pública.
6. Espera a que estén estables y muestra la URL de cada API.

Si las IPs no aparecen o quieres verlas de nuevo: `.\aws\05-endpoints.ps1`

**Consola:** ECS → Clústeres → `microservicios-cluster` → Servicios (4 en estado *Activo*, 1/1 tareas) → Tareas → abre una: *Tipo de lanzamiento FARGATE*, IP pública, definición de tarea, variables de entorno.

> Atajo: `.\aws\desplegar-todo.ps1` ejecuta los pasos 2 a 5 seguidos.

## 6. Validación (Parte 5)

| Lo que pide el enunciado | Cómo se demuestra |
|---|---|
| Los 4 servicios corren en Fargate | `.\aws\05-endpoints.ps1` (columna Estado: `RUNNING (FARGATE)`) y la consola de ECS |
| Las APIs son accesibles por sus puertos | Abrir `http://IP:8000/docs` en el navegador; `.\aws\06-probar.ps1` |
| Los CRUD funcionan | `.\aws\06-probar.ps1` crea, consulta, actualiza y elimina en las 4 APIs |
| Cada microservicio usa su base AWS | `/health` responde `"engine": "dynamodb", "db": "dynamodb:users_table"`; en DynamoDB → Explorar elementos se ven los registros recién creados |
| Persistencia al reemplazar tareas | `.\aws\07-reemplazar-tareas.ps1`: cambian el ID de tarea y la IP, pero los datos siguen |
| Permisos correctos | Política del rol en IAM (solo su tabla). Prueba opcional abajo |
| Logs en CloudWatch | `.\aws\08-logs.ps1` o consola CloudWatch → Grupos de registros → `/ecs/orders-api` |

### Prueba opcional de permisos (para el video)

Demuestra que una API **no** puede usar la tabla de otra. Cambia temporalmente la tabla de `orders-api` a `users_table`:

1. Edita `aws/task-definitions/orders-api.json` y pon `"value": "users_table"` en `DYNAMODB_TABLE`.
2. Ejecuta `.\aws\04-ecs.ps1`. El servicio no se estabiliza: la tarea se detiene sola.
3. Muestra en `.\aws\08-logs.ps1 -Servicio orders-api` el error `AccessDeniedException ... is not authorized to perform: dynamodb:DescribeTable on resource: ...table/users_table`.
4. Devuelve el valor a `orders_table` y ejecuta `.\aws\04-ecs.ps1` otra vez.

(Con `LabRole` de AWS Academy esta prueba no da error, porque ese rol tiene acceso a todo. En ese caso basta con mostrar la política.)

## 7. Guion sugerido para el video (8-12 min)

1. **Intro (30 s):** muestra el README y el diagrama: 4 APIs, 4 lenguajes, SQLite en local y DynamoDB en AWS, elegido con `DB_ENGINE`.
2. **Código (1 min):** abre `users-api-python/db.py`: las dos clases y `build_repo()`. Menciona que Java, Go y JS siguen el mismo patrón (`AuthStore`, `Store`, `buildRepo`).
3. **Local (1.5 min):** `docker compose up -d --build`, `docker compose ps`, `docker volume ls`, `.\aws\06-probar.ps1 -Local`, `/health` con `engine: sqlite`.
4. **DynamoDB (1 min):** `01-dynamodb.ps1` y las 4 tablas en la consola.
5. **ECR (1.5 min):** `02-ecr.ps1` (puedes adelantar el video durante el build) y los repositorios en la consola.
6. **IAM + ECS Fargate (2 min):** `03-iam.ps1`, `04-ecs.ps1`, consola de ECS: clúster, 4 servicios, una tarea con FARGATE, IP pública y variables de entorno; la política de un rol de tarea.
7. **Pruebas (1.5 min):** `06-probar.ps1`, abrir `http://IP:8000/docs` en el navegador, y en DynamoDB → *Explorar elementos* mostrar los registros creados en cada tabla.
8. **Persistencia (1.5 min):** `07-reemplazar-tareas.ps1`: IDs e IPs nuevos y los mismos datos.
9. **Logs (30 s):** CloudWatch → `/ecs/auth-api`, se ven los arranques y las peticiones.
10. **Cierre (30 s):** `99-limpiar.ps1` y la consola vacía.

## 8. Subir a GitHub

```powershell
git init
git add .
git commit -m "Microservicios en AWS ECS Fargate con DynamoDB"
git branch -M main
git remote add origin https://github.com/<tu-usuario>/<tu-repo>.git
git push -u origin main
```

El repositorio debe ser **público**. Antes de subir, revisa con `git status` que no aparezca `aws/.tmp/` ni ningún archivo con claves.

## 9. Borrar todo al terminar

```powershell
.\aws\99-limpiar.ps1
```

Pide escribir `BORRAR`. Elimina servicios, definiciones de tarea, clúster, repositorios ECR, tablas, logs, grupo de seguridad y roles de tarea. Después revisa en la consola que no quede nada en ECS, ECR y DynamoDB.

**Costo aproximado:** 4 tareas Fargate pequeñas cuestan unos pocos centavos por hora. DynamoDB bajo demanda con estas pruebas es prácticamente gratis. Lo caro es olvidarse los servicios encendidos varios días.

## 10. Errores frecuentes

| Síntoma | Causa y solución |
|---|---|
| `No se encontró AWS CLI` | Instala AWS CLI v2 y abre una ventana nueva de PowerShell |
| `ExpiredToken` / `InvalidClientTokenId` | Credenciales vencidas (AWS Academy): cópialas otra vez |
| `docker login falló` | Docker Desktop cerrado |
| `AccessDenied` al crear roles (AWS Academy) | Falta `$UseLabRole = $true` en `aws/_comun.ps1` |
| La tarea pasa a STOPPED enseguida | Mira el motivo en ECS → Tareas → Detenidas, y los logs con `.\aws\08-logs.ps1 -Servicio <nombre>`. Casi siempre es la tabla con otro nombre o falta de permisos |
| `CannotPullContainerError` | La imagen no está en ECR (ejecuta `02-ecr.ps1`) o la tarea no tiene IP pública |
| `ResourceNotFoundException` en los logs | La tabla no existe: ejecuta `01-dynamodb.ps1` |
| `ecs wait services-stable` termina con `Max attempts exceeded` | La Auth API (Java) puede tardar en arrancar. Ejecuta `05-endpoints.ps1` un minuto después |
| El navegador no abre `http://IP:8001` | Comprueba que la IP es la actual (cambia al reemplazar tareas) y que tu red no bloquea puertos 8000-8003 |
| `no space left on device` al construir en AWS CloudShell | CloudShell tiene poco disco para Docker. Ejecuta `docker system prune -af` y sube las imágenes de una en una: `pwsh ./aws/02-ecr.ps1 -Solo orders-api` |
| No había VPC por defecto | `04-ecs.ps1` la crea solo con `aws ec2 create-default-vpc` (no cuesta nada) |
| `No se puede cargar el archivo ... no está firmado` | Falta `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` |
