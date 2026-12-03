# Parte 3/4: roles IAM.
#
#  - ecsTaskExecutionRole: lo usa ECS para descargar la imagen de ECR y enviar logs a CloudWatch.
#  - <servicio>-task-role: lo usa el código de cada API. Su política solo permite acceder a
#    SU propia tabla DynamoDB, así cada microservicio accede exclusivamente a su base de datos.
. "$PSScriptRoot\_comun.ps1"

if ($UseLabRole) {
    Write-Paso "AWS Academy: se usará el rol LabRole para todo (no se crean roles)."
    return
}

$trust = Join-Path $AwsDir "iam/ecs-tasks-trust-policy.json"

# 1. Rol de ejecución
Write-Paso "Rol de ejecución: $ExecRoleName"
if (Test-Aws iam get-role --role-name $ExecRoleName) {
    Write-Host "Ya existe."
} else {
    Invoke-Aws iam create-role --role-name $ExecRoleName `
        --assume-role-policy-document "file://$trust" | Out-Null
    Write-Host "Creado."
}
Invoke-Aws iam attach-role-policy --role-name $ExecRoleName `
    --policy-arn "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"

# 2. Un rol de tarea por microservicio, con acceso solo a su tabla
foreach ($s in $Services) {
    $rol = "$($s.Name)-task-role"
    Write-Paso "Rol de tarea: $rol  ->  solo tabla $($s.Table)"

    if (-not (Test-Aws iam get-role --role-name $rol)) {
        Invoke-Aws iam create-role --role-name $rol `
            --assume-role-policy-document "file://$trust" | Out-Null
        Write-Host "Creado."
    } else {
        Write-Host "Ya existe."
    }

    $politica = Expand-Plantilla (Join-Path $AwsDir "iam/dynamodb-table-policy.json") @{
        REGION = $Region; ACCOUNT_ID = $AccountId; TABLE = $s.Table
    }
    $archivo = Join-Path $TmpDir "$rol-policy.json"
    Write-Utf8NoBom $archivo $politica
    Invoke-Aws iam put-role-policy --role-name $rol `
        --policy-name "$($s.Table)-access" `
        --policy-document "file://$archivo"
    Write-Host "Política $($s.Table)-access aplicada."
}

Write-Paso "Esperando 15 s a que IAM propague los roles"
Start-Sleep -Seconds 15
