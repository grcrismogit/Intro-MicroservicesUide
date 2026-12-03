# Parte 5: prueba los endpoints de las 4 APIs desplegadas en AWS.
#
#   .\aws\06-probar.ps1             # crea, consulta, actualiza (y borra uno de prueba) en cada API
#   .\aws\06-probar.ps1 -SoloLeer   # solo lista lo que hay (para demostrar la persistencia)
#   .\aws\06-probar.ps1 -Local      # lo mismo contra Docker Compose (localhost)
param([switch]$SoloLeer, [switch]$Local)

if ($Local) {
    $u = @{ "users-api" = "http://localhost:8000"; "auth-api" = "http://localhost:8001";
            "orders-api" = "http://localhost:8002"; "products-api" = "http://localhost:8003" }
} else {
    $archivo = Join-Path $PSScriptRoot ".tmp/endpoints.json"
    if (-not (Test-Path $archivo)) { & "$PSScriptRoot\05-endpoints.ps1" }
    $j = Get-Content -Raw $archivo | ConvertFrom-Json
    $u = @{}
    foreach ($p in $j.PSObject.Properties) { $u[$p.Name] = $p.Value }
}

function Show([string]$Titulo, $Datos) {
    Write-Host ""
    Write-Host ">> $Titulo" -ForegroundColor Yellow
    if ($null -eq $Datos) { return }
    Write-Host ($Datos | ConvertTo-Json -Depth 5)
}

function Call([string]$Metodo, [string]$Url, $Cuerpo) {
    try {
        if ($null -ne $Cuerpo) {
            $json = $Cuerpo | ConvertTo-Json -Compress
            # UTF-8 explícito para que las tildes lleguen bien desde Windows PowerShell
            Invoke-RestMethod -Method $Metodo -Uri $Url -ContentType "application/json; charset=utf-8" `
                -Body ([System.Text.Encoding]::UTF8.GetBytes($json))
        } else {
            Invoke-RestMethod -Method $Metodo -Uri $Url
        }
    } catch {
        # Respuestas 4xx/5xx (por ejemplo, el 401 del login inválido): se muestran como resultado
        [pscustomobject]@{
            http_status = [int]$_.Exception.Response.StatusCode
            respuesta   = $_.ErrorDetails.Message
        }
    }
}

$n = Get-Random -Maximum 100000   # para no repetir emails/usuarios entre ejecuciones

# ---------------- Health: confirma que cada API usa su base de datos ----------------
foreach ($k in "users-api", "auth-api", "orders-api", "products-api") {
    Show "GET $($u[$k])/health" (Call GET "$($u[$k])/health")
}

if (-not $SoloLeer) {
    # ---------------- Users API (Python) ----------------
    $user = Call POST "$($u['users-api'])/users" @{ name = "Ana"; email = "ana$n@test.com"; password = "1234" }
    Show "POST /users" $user
    if ($user) {
        Show "PUT /users/$($user.id)" (Call PUT "$($u['users-api'])/users/$($user.id)" @{ name = "Ana María" })
        Show "GET /users/$($user.id)" (Call GET "$($u['users-api'])/users/$($user.id)")
    }

    # ---------------- Auth API (Java) ----------------
    Show "POST /register" (Call POST "$($u['auth-api'])/register" @{ username = "cris$n"; password = "secreta" })
    Show "POST /login (válido)" (Call POST "$($u['auth-api'])/login" @{ username = "admin"; password = "admin123" })
    Show "POST /login (inválido, debe dar 401)" (Call POST "$($u['auth-api'])/login" @{ username = "admin"; password = "mala" })

    # ---------------- Orders API (Go) ----------------
    $order = Call POST "$($u['orders-api'])/orders" @{ customer = "Ana"; product = "Laptop"; quantity = 2; total = 2401 }
    Show "POST /orders" $order
    if ($order) {
        Show "PATCH /orders/$($order.id)/status" (Call PATCH "$($u['orders-api'])/orders/$($order.id)/status" @{ status = "enviado" })
    }

    # ---------------- Products API (JavaScript) ----------------
    $prod = Call POST "$($u['products-api'])/products" @{ name = "Laptop"; description = "15 pulgadas"; price = 1200.5; stock = 10 }
    Show "POST /products" $prod
    if ($prod) {
        Show "PUT /products/$($prod.id)" (Call PUT "$($u['products-api'])/products/$($prod.id)" @{ stock = 8 })
    }
    $tmp = Call POST "$($u['products-api'])/products" @{ name = "Producto temporal"; price = 1 }
    if ($tmp) { Show "DELETE /products/$($tmp.id)" (Call DELETE "$($u['products-api'])/products/$($tmp.id)") }
}

# ---------------- Listados: lo que hay guardado en cada base ----------------
Show "GET /users"          (Call GET "$($u['users-api'])/users")
Show "GET /login-attempts" (Call GET "$($u['auth-api'])/login-attempts")
Show "GET /orders"         (Call GET "$($u['orders-api'])/orders")
Show "GET /products"       (Call GET "$($u['products-api'])/products")
