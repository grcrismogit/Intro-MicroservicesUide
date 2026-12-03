# =============================================================================
#  Configuración compartida por todos los scripts de despliegue.
#  Los demás scripts lo cargan con:  . "$PSScriptRoot\_comun.ps1"
#  Edita SOLO esta primera sección si lo necesitas.
# =============================================================================

$Region     = "us-east-1"               # región de AWS (AWS Academy solo permite us-east-1)
$Cluster    = "microservicios-cluster"  # nombre del clúster ECS
$SgName     = "microservicios-sg"       # grupo de seguridad de las tareas Fargate
$ExecRoleName = "ecsTaskExecutionRole"  # rol que usa ECS para bajar imágenes de ECR y escribir logs

# Pon $true si usas AWS Academy Learner Lab: allí no se pueden crear roles IAM
# y todas las tareas usan el rol "LabRole" que ya viene creado.
$UseLabRole = $false

# Un microservicio = un directorio, un puerto, un repositorio ECR, un servicio ECS y una tabla DynamoDB
$Services = @(
    [pscustomobject]@{ Name = "users-api";    Dir = "users-api-python"; Port = 8000; Table = "users_table";    Key = "id"; KeyType = "N" },
    [pscustomobject]@{ Name = "auth-api";     Dir = "auth-api-java";    Port = 8001; Table = "auth_table";     Key = "pk"; KeyType = "S" },
    [pscustomobject]@{ Name = "orders-api";   Dir = "orders-api-go";    Port = 8002; Table = "orders_table";   Key = "id"; KeyType = "N" },
    [pscustomobject]@{ Name = "products-api"; Dir = "products-api-js";  Port = 8003; Table = "products_table"; Key = "id"; KeyType = "N" }
)

# =============================================================================
#  A partir de aquí no hace falta tocar nada
# =============================================================================

# Los errores de "aws" se revisan a mano con $LASTEXITCODE (ver Invoke-Aws)
$ErrorActionPreference = "Continue"

$AwsDir   = $PSScriptRoot
$RepoRoot = Split-Path -Parent $PSScriptRoot
$TmpDir   = Join-Path $AwsDir ".tmp"            # archivos generados (está en .gitignore)
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

function Write-Paso([string]$Texto) {
    Write-Host ""
    Write-Host "==> $Texto" -ForegroundColor Cyan
}

# Ejecuta "aws ..." y detiene el script si el comando falla
function Invoke-Aws {
    $salida = & aws @args
    if ($LASTEXITCODE -ne 0) { throw "Falló el comando: aws $($args -join ' ')" }
    $salida
}

# Igual que Invoke-Aws pero devuelve el JSON ya convertido en objeto
function Invoke-AwsJson {
    $texto = (Invoke-Aws @args --output json) | Out-String
    if ($texto.Trim()) { $texto | ConvertFrom-Json }
}

# Devuelve $true si el comando funciona (sirve para preguntar "¿ya existe?")
function Test-Aws {
    & aws @args 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}

# Escribe un archivo UTF-8 sin BOM (AWS CLI no acepta el BOM de Windows PowerShell)
function Write-Utf8NoBom([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# Reemplaza <CLAVE> por su valor en una plantilla JSON
function Expand-Plantilla([string]$Archivo, [hashtable]$Valores) {
    $texto = Get-Content -Raw -Path $Archivo
    foreach ($k in $Valores.Keys) { $texto = $texto.Replace("<$k>", [string]$Valores[$k]) }
    $texto
}

if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
    throw "No se encontró AWS CLI. Instálalo desde https://aws.amazon.com/cli/ y ejecuta 'aws configure'."
}

$AccountId = (Invoke-Aws sts get-caller-identity --query Account --output text | Out-String).Trim()
$Registry  = "${AccountId}.dkr.ecr.${Region}.amazonaws.com"

function Get-ExecRoleArn {
    if ($UseLabRole) { "arn:aws:iam::${AccountId}:role/LabRole" }
    else { "arn:aws:iam::${AccountId}:role/${ExecRoleName}" }
}

function Get-TaskRoleArn($Servicio) {
    if ($UseLabRole) { "arn:aws:iam::${AccountId}:role/LabRole" }
    else { "arn:aws:iam::${AccountId}:role/$($Servicio.Name)-task-role" }
}

Write-Host "Cuenta AWS: $AccountId | Región: $Region" -ForegroundColor DarkGray
