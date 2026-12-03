# Elimina TODOS los recursos de AWS creados por estos scripts, para no generar costos.
#
#   .\aws\99-limpiar.ps1                       # pide confirmación
#   .\aws\99-limpiar.ps1 -BorrarRolEjecucion   # también borra ecsTaskExecutionRole
param([switch]$BorrarRolEjecucion)

. "$PSScriptRoot\_comun.ps1"

Write-Host ""
Write-Host "Se borrarán: servicios ECS, clúster, repositorios ECR (con sus imágenes)," -ForegroundColor Red
Write-Host "tablas DynamoDB (con sus datos), logs, grupo de seguridad y roles de tarea." -ForegroundColor Red
if ((Read-Host "Escribe BORRAR para continuar") -ne "BORRAR") { Write-Host "Cancelado."; return }

$nombres = $Services | ForEach-Object { $_.Name }

# 1. Servicios ECS
Write-Paso "Servicios ECS"
foreach ($s in $Services) {
    if (Test-Aws ecs delete-service --cluster $Cluster --service $s.Name --force --region $Region) {
        Write-Host "Eliminando $($s.Name)..."
    }
}
& aws ecs wait services-inactive --cluster $Cluster --services $nombres --region $Region 2>$null

# 2. Definiciones de tarea (todas las revisiones)
Write-Paso "Definiciones de tarea"
foreach ($s in $Services) {
    $defs = Invoke-AwsJson ecs list-task-definitions --family-prefix $s.Name --region $Region
    foreach ($arn in $defs.taskDefinitionArns) {
        Invoke-Aws ecs deregister-task-definition --task-definition $arn --region $Region | Out-Null
        Write-Host "Desregistrada $arn"
    }
}

# 3. Clúster
Write-Paso "Clúster"
if (Test-Aws ecs delete-cluster --cluster $Cluster --region $Region) { Write-Host "Eliminado $Cluster" }

# 4. Repositorios ECR
Write-Paso "Repositorios ECR"
foreach ($s in $Services) {
    if (Test-Aws ecr delete-repository --repository-name $s.Name --force --region $Region) { Write-Host "Eliminado $($s.Name)" }
}

# 5. Tablas DynamoDB
Write-Paso "Tablas DynamoDB"
foreach ($s in $Services) {
    if (Test-Aws dynamodb delete-table --table-name $s.Table --region $Region) { Write-Host "Eliminada $($s.Table)" }
}

# 6. Logs
Write-Paso "CloudWatch Logs"
foreach ($s in $Services) {
    if (Test-Aws logs delete-log-group --log-group-name "/ecs/$($s.Name)" --region $Region) { Write-Host "Eliminado /ecs/$($s.Name)" }
}

# 7. Grupo de seguridad (se reintenta: las interfaces de red de Fargate tardan en liberarse)
Write-Paso "Grupo de seguridad"
$VpcId = (aws ec2 describe-vpcs --filters "Name=isDefault,Values=true" --query "Vpcs[0].VpcId" --output text --region $Region | Out-String).Trim()
$SgId = (aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VpcId" "Name=group-name,Values=$SgName" `
    --query "SecurityGroups[0].GroupId" --output text --region $Region | Out-String).Trim()
if ($SgId -and $SgId -ne "None") {
    $ok = $false
    for ($i = 1; $i -le 12 -and -not $ok; $i++) {
        $ok = Test-Aws ec2 delete-security-group --group-id $SgId --region $Region
        if (-not $ok) { Write-Host "Aún en uso, reintento $i/12 en 10 s..."; Start-Sleep -Seconds 10 }
    }
    if ($ok) { Write-Host "Eliminado $SgName" } else { Write-Host "No se pudo borrar $SgName; bórralo a mano en EC2 > Security Groups." -ForegroundColor Yellow }
}

# 8. Roles IAM
if (-not $UseLabRole) {
    Write-Paso "Roles IAM"
    foreach ($s in $Services) {
        $rol = "$($s.Name)-task-role"
        & aws iam delete-role-policy --role-name $rol --policy-name "$($s.Table)-access" 2>$null
        if (Test-Aws iam delete-role --role-name $rol) { Write-Host "Eliminado $rol" }
    }
    if ($BorrarRolEjecucion) {
        & aws iam detach-role-policy --role-name $ExecRoleName --policy-arn "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy" 2>$null
        if (Test-Aws iam delete-role --role-name $ExecRoleName) { Write-Host "Eliminado $ExecRoleName" }
    } else {
        Write-Host "Se conserva $ExecRoleName (no cuesta nada). Usa -BorrarRolEjecucion para borrarlo."
    }
}

Write-Paso "Listo. Revisa la consola de AWS (ECS, ECR, DynamoDB) para confirmar que no queda nada."
