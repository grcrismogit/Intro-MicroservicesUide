# Parte 5: consulta los registros de ejecución en CloudWatch Logs.
#
#   .\aws\08-logs.ps1                       # últimos 30 min de los 4 servicios
#   .\aws\08-logs.ps1 -Servicio auth-api    # solo uno
#   .\aws\08-logs.ps1 -Seguir -Servicio orders-api   # en vivo (Ctrl+C para salir)
param([string]$Servicio, [string]$Desde = "30m", [switch]$Seguir)

. "$PSScriptRoot\_comun.ps1"

$lista = $Services
if ($Servicio) { $lista = $Services | Where-Object { $_.Name -eq $Servicio } }

foreach ($s in $lista) {
    Write-Paso "CloudWatch Logs: /ecs/$($s.Name)"
    $extra = @()
    if ($Seguir) { $extra += "--follow" }
    aws logs tail "/ecs/$($s.Name)" --since $Desde --format short --region $Region @extra
}
