# Parte 3: clúster ECS, grupo de seguridad, definiciones de tarea y 4 servicios Fargate.
# Cada tarea recibe una IP pública, así las APIs son accesibles desde internet en su puerto.
. "$PSScriptRoot\_comun.ps1"

# 1. Clúster
Write-Paso "Clúster ECS: $Cluster"
$c = Invoke-AwsJson ecs describe-clusters --clusters $Cluster --region $Region
if ($c.clusters | Where-Object { $_.status -eq "ACTIVE" }) {
    Write-Host "Ya existe."
} else {
    Invoke-Aws ecs create-cluster --cluster-name $Cluster --region $Region | Out-Null
    Write-Host "Creado."
}

# 2. Grupos de logs de CloudWatch (uno por servicio, se guardan 7 días)
foreach ($s in $Services) {
    $lg = "/ecs/$($s.Name)"
    $existe = Invoke-AwsJson logs describe-log-groups --log-group-name-prefix $lg --region $Region
    if (-not ($existe.logGroups | Where-Object { $_.logGroupName -eq $lg })) {
        Invoke-Aws logs create-log-group --log-group-name $lg --region $Region
        Invoke-Aws logs put-retention-policy --log-group-name $lg --retention-in-days 7 --region $Region
        Write-Host "Grupo de logs $lg creado."
    }
}

# 3. Red: VPC por defecto, sus subredes públicas y un grupo de seguridad con los puertos 8000-8003
Write-Paso "Red"
$VpcId = (Invoke-Aws ec2 describe-vpcs --filters "Name=isDefault,Values=true" `
    --query "Vpcs[0].VpcId" --output text --region $Region | Out-String).Trim()
if (-not $VpcId -or $VpcId -eq "None") {
    # Si la VPC por defecto se borró alguna vez, se vuelve a crear (no tiene costo)
    Write-Host "No hay VPC por defecto en $Region; creándola con 'aws ec2 create-default-vpc'..."
    $VpcId = (Invoke-Aws ec2 create-default-vpc --query "Vpc.VpcId" --output text --region $Region | Out-String).Trim()
    Start-Sleep -Seconds 15
}

$Subnets = (Invoke-Aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VpcId" "Name=default-for-az,Values=true" `
    --query "Subnets[].SubnetId" --output text --region $Region | Out-String).Trim() -split "\s+"

$SgId = (Invoke-Aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VpcId" "Name=group-name,Values=$SgName" `
    --query "SecurityGroups[0].GroupId" --output text --region $Region | Out-String).Trim()
if (-not $SgId -or $SgId -eq "None") {
    $SgId = (Invoke-Aws ec2 create-security-group --group-name $SgName --vpc-id $VpcId `
        --description "Acceso publico a las 4 APIs (8000-8003)" `
        --query GroupId --output text --region $Region | Out-String).Trim()
    Invoke-Aws ec2 authorize-security-group-ingress --group-id $SgId `
        --protocol tcp --port 8000-8003 --cidr 0.0.0.0/0 --region $Region | Out-Null
    Write-Host "Grupo de seguridad $SgName creado ($SgId), entrada TCP 8000-8003."
}
Write-Host "VPC: $VpcId"
Write-Host "Subredes: $($Subnets -join ', ')"
Write-Host "Grupo de seguridad: $SgId"

$red = @{ awsvpcConfiguration = @{ subnets = @($Subnets); securityGroups = @($SgId); assignPublicIp = "ENABLED" } }
$redArchivo = Join-Path $TmpDir "network-configuration.json"
Write-Utf8NoBom $redArchivo ($red | ConvertTo-Json -Depth 5)

# 4. Definiciones de tarea (plantillas en aws/task-definitions)
foreach ($s in $Services) {
    Write-Paso "Definición de tarea: $($s.Name)"
    $json = Expand-Plantilla (Join-Path $AwsDir "task-definitions/$($s.Name).json") @{
        ACCOUNT_ID         = $AccountId
        REGION             = $Region
        EXECUTION_ROLE_ARN = (Get-ExecRoleArn)
        TASK_ROLE_ARN      = (Get-TaskRoleArn $s)
    }
    $archivo = Join-Path $TmpDir "$($s.Name)-taskdef.json"
    Write-Utf8NoBom $archivo $json
    $arn = Invoke-Aws ecs register-task-definition --cli-input-json "file://$archivo" `
        --query "taskDefinition.taskDefinitionArn" --output text --region $Region
    Write-Host "Registrada: $arn"
}

# 5. Servicios Fargate (uno por microservicio, 1 tarea cada uno)
foreach ($s in $Services) {
    Write-Paso "Servicio Fargate: $($s.Name)"
    $svc = Invoke-AwsJson ecs describe-services --cluster $Cluster --services $s.Name --region $Region
    if ($svc.services | Where-Object { $_.status -eq "ACTIVE" }) {
        Invoke-Aws ecs update-service --cluster $Cluster --service $s.Name `
            --task-definition $s.Name --desired-count 1 --force-new-deployment --region $Region | Out-Null
        Write-Host "Actualizado con la última definición de tarea."
    } else {
        Invoke-Aws ecs create-service --cluster $Cluster --service-name $s.Name `
            --task-definition $s.Name --desired-count 1 `
            --launch-type FARGATE --platform-version LATEST `
            --network-configuration "file://$redArchivo" --region $Region | Out-Null
        Write-Host "Creado."
    }
}

Write-Paso "Esperando a que los 4 servicios estén estables (puede tardar 2-5 minutos)"
Invoke-Aws ecs wait services-stable --cluster $Cluster --services ($Services | ForEach-Object { $_.Name }) --region $Region

& "$PSScriptRoot\05-endpoints.ps1"
