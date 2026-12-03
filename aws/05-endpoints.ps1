# Muestra la IP pública y la URL de cada API desplegada en Fargate.
# La IP cambia cada vez que una tarea se reemplaza: vuelve a ejecutar este script cuando pase.
. "$PSScriptRoot\_comun.ps1"

Write-Paso "Tareas Fargate en ejecución"
$filas = @()
foreach ($s in $Services) {
    $lista = Invoke-AwsJson ecs list-tasks --cluster $Cluster --service-name $s.Name --desired-status RUNNING --region $Region
    if (-not $lista.taskArns) {
        $filas += [pscustomobject]@{ Servicio = $s.Name; Estado = "SIN TAREAS"; Tarea = ""; Tabla = $s.Table; URL = "" }
        continue
    }
    $t   = (Invoke-AwsJson ecs describe-tasks --cluster $Cluster --tasks $lista.taskArns[0] --region $Region).tasks[0]
    $eni = ($t.attachments[0].details | Where-Object { $_.name -eq "networkInterfaceId" }).value
    $ip  = (Invoke-Aws ec2 describe-network-interfaces --network-interface-ids $eni `
        --query "NetworkInterfaces[0].Association.PublicIp" --output text --region $Region | Out-String).Trim()
    $filas += [pscustomobject]@{
        Servicio = $s.Name
        Estado   = "$($t.lastStatus) ($($t.launchType))"
        Tarea    = ($t.taskArn -split "/")[-1].Substring(0, 8)
        Tabla    = $s.Table
        URL      = "http://${ip}:$($s.Port)"
    }
}
$filas | Format-Table -AutoSize

# Se guardan para que 06-probar.ps1 sepa a dónde llamar
$urls = @{}
foreach ($f in $filas) { $urls[$f.Servicio] = $f.URL }
Write-Utf8NoBom (Join-Path $TmpDir "endpoints.json") ($urls | ConvertTo-Json)
