# Parte 5: demuestra la persistencia.
# Fuerza un nuevo despliegue: ECS detiene las tareas actuales y arranca otras nuevas
# (contenedores nuevos, IPs nuevas). Como los datos viven en DynamoDB, siguen ahí.
. "$PSScriptRoot\_comun.ps1"

Write-Paso "Tareas ANTES del reemplazo"
& "$PSScriptRoot\05-endpoints.ps1"

foreach ($s in $Services) {
    Write-Paso "Reemplazando la tarea de $($s.Name)"
    Invoke-Aws ecs update-service --cluster $Cluster --service $s.Name --force-new-deployment --region $Region | Out-Null
}

Write-Paso "Esperando a que las tareas nuevas estén en ejecución (2-5 minutos)"
Invoke-Aws ecs wait services-stable --cluster $Cluster --services ($Services | ForEach-Object { $_.Name }) --region $Region

Write-Paso "Tareas DESPUÉS del reemplazo (IDs e IPs nuevos)"
& "$PSScriptRoot\05-endpoints.ps1"

Write-Paso "Los datos siguen en DynamoDB"
& "$PSScriptRoot\06-probar.ps1" -SoloLeer
