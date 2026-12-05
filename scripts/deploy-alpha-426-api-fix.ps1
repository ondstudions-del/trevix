# Hotfix: rutas API 4.2.6 (TUS sin prefijo trevix/ duplicado)
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-deploy.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$prefix = ''
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')

function Upload-Tus([string]$rel, [string]$SiteRootKey) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $key = if ($SiteRootKey) { $SiteRootKey } else { $prefix + $rel }
    $enc = [uri]::EscapeDataString($key).Replace('%2F', '/')
    $url = "$base/$enc`?override=true"
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $key $c1/$c2" }
    Write-Host "OK $key"
}

$app = @(
    'app/Api/routes.php',
    'app/Api/Controllers/AdminController.php',
    'app/Api/Controllers/ModerationController.php',
    'app/Models/Song.php',
    'app/Services/MusicService.php',
    'app/Models/Community.php',
    'app/Models/Notification.php',
    'app/Services/Moderation.php'
)
foreach ($r in $app) { Upload-Tus $r '' }
Upload-Tus '_migrate_066_library_originals.php' '_migrate_066_library_originals.php'
Write-Host 'Verificando admin/gifts...'
$code = (curl.exe -s -o NUL -w '%{http_code}' 'https://treviix.app/api/v1/admin/gifts').Trim()
Write-Host "HTTP admin/gifts => $code (esperado 401, no 404)"
if ($code -eq '404') { throw 'routes.php sigue sin desplegarse en la ruta correcta' }
Write-Host 'DEPLOY API 4.2.6 hotfix OK'