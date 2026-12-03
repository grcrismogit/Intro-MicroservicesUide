# Parte 2: crea un repositorio ECR por microservicio, construye las imágenes y las sube.
#
#   .\aws\02-ecr.ps1                      # los cuatro
#   .\aws\02-ecr.ps1 -Solo orders-api     # solo uno (por ejemplo, después de cambiar su código)
param([string[]]$Solo)

. "$PSScriptRoot\_comun.ps1"

$lista = $Services
if ($Solo) { $lista = $Services | Where-Object { $Solo -contains $_.Name } }

# 1. Repositorios
foreach ($s in $lista) {
    Write-Paso "Repositorio ECR: $($s.Name)"
    if (Test-Aws ecr describe-repositories --repository-names $s.Name --region $Region) {
        Write-Host "Ya existe."
    } else {
        Invoke-Aws ecr create-repository --repository-name $s.Name --region $Region `
            --image-scanning-configuration scanOnPush=true | Out-Null
        Write-Host "Creado."
    }
}

# 2. Autenticar Docker contra ECR (el token dura 12 horas)
Write-Paso "docker login en $Registry"
$token = Invoke-Aws ecr get-login-password --region $Region
$token | docker login --username AWS --password-stdin $Registry
if ($LASTEXITCODE -ne 0) { throw "docker login falló. ¿Está abierto Docker Desktop?" }

# 3. Construir, etiquetar y subir
foreach ($s in $lista) {
    $local  = "$($s.Name):latest"
    $remota = "$Registry/$($s.Name):latest"
    $dir    = Join-Path $RepoRoot $s.Dir

    Write-Paso "Construyendo $local desde $($s.Dir)"
    docker build --platform linux/amd64 -t $local $dir
    if ($LASTEXITCODE -ne 0) { throw "Falló docker build de $($s.Name)" }

    Write-Paso "Etiquetando y subiendo $remota"
    docker tag $local $remota
    docker push $remota
    if ($LASTEXITCODE -ne 0) { throw "Falló docker push de $($s.Name)" }
}

# 4. Verificar que las imágenes están en ECR
Write-Paso "Imágenes disponibles en ECR"
foreach ($s in $lista) {
    Invoke-Aws ecr describe-images --repository-name $s.Name --region $Region `
        --query "imageDetails[].{Repositorio:repositoryName,Tag:imageTags[0],Subida:imagePushedAt,Bytes:imageSizeInBytes}" `
        --output table
}
