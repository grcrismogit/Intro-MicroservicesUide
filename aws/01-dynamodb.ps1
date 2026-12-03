# Parte 4 (opción B): crea una tabla DynamoDB independiente para cada microservicio.
# Modo de capacidad: bajo demanda (PAY_PER_REQUEST), se paga solo por lo que se usa.
. "$PSScriptRoot\_comun.ps1"

foreach ($s in $Services) {
    Write-Paso "Tabla $($s.Table)  (clave de partición: $($s.Key), tipo $($s.KeyType))"
    if (Test-Aws dynamodb describe-table --table-name $s.Table --region $Region) {
        Write-Host "Ya existe, no se toca."
        continue
    }
    Invoke-Aws dynamodb create-table --region $Region `
        --table-name $s.Table `
        --billing-mode PAY_PER_REQUEST `
        --attribute-definitions "AttributeName=$($s.Key),AttributeType=$($s.KeyType)" `
        --key-schema "AttributeName=$($s.Key),KeyType=HASH" `
        --tags "Key=Proyecto,Value=microservicios" | Out-Null
    Write-Host "Creada."
}

Write-Paso "Esperando a que las tablas estén ACTIVE"
foreach ($s in $Services) {
    Invoke-Aws dynamodb wait table-exists --table-name $s.Table --region $Region
}

Invoke-Aws dynamodb list-tables --region $Region --output table
