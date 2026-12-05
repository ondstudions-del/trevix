# Alpha 4.2.5 · biblioteca oculta + admin música
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-deploy.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$prefix = if ($cfg.prefix) { [string]$cfg.prefix } else { '' }
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')

function Upload-Tus([string]$rel, [switch]$AtTrevixRoot) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $key = if ($AtTrevixRoot) { $rel } else { $prefix + $rel }
    $enc = [uri]::EscapeDataString($key).Replace('%2F', '/')
    $url = if ($base -match 'public_html(/trevix)?$' -or $base -match '/tus$') {
        "$base/$enc`?override=true"
    } else {
        "$base/tus/$enc`?override=true"
    }
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $key $c1/$c2" }
    Write-Host "OK $key"
}

$app = @(
    'app/Models/Song.php',
    'app/Models/AdminStats.php',
    'app/Services/Moderation.php',
    'app/Services/MusicService.php',
    'app/Services/AdminBadges.php',
    'app/Controllers/Admin/MusicController.php',
    'app/Views/admin/music.php',
    'app/Api/Controllers/MusicController.php',
    'app/Api/Present.php'
)
foreach ($r in $app) { Upload-Tus $r }
Upload-Tus '_migrate_064.php' -AtTrevixRoot
Write-Host 'DEPLOY Alpha 4.2.5 servidor OK'