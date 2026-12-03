# Ejecuta todo el despliegue en orden: DynamoDB -> ECR -> IAM -> ECS/Fargate.
# Puedes volver a ejecutarlo: lo que ya existe no se duplica.
$ErrorActionPreference = "Stop"
& "$PSScriptRoot\01-dynamodb.ps1"
& "$PSScriptRoot\02-ecr.ps1"
& "$PSScriptRoot\03-iam.ps1"
& "$PSScriptRoot\04-ecs.ps1"
Write-Host ""
Write-Host "Despliegue terminado. Prueba las APIs con:  .\aws\06-probar.ps1" -ForegroundColor Green
