# Restaura archivos críticos del sitio (tras un TUS parcial). JWT del File Manager → tus-treviix-livekit.json
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-treviix-livekit.json")

$ErrorActionPreference = 'Stop'
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
& (Join-Path $PSScriptRoot 'deploy-livekit.ps1') -TusBase $cfg.tus_base -Auth $cfg.auth -Rest $cfg.rest

$extra = @(
    'index.php', 'feed.php', 'app/bootstrap.php',
    'app/Core/Database.php', 'app/Models/User.php',
    'app/Controllers/FeedController.php', 'app/Controllers/LandingController.php'
)
$h = @('-H', "X-Auth: $($cfg.auth)", '-H', "X-Auth-Rest: $($cfg.rest)", '-H', 'Tus-Resumable: 1.0.0')
$base = [string]$cfg.tus_base
foreach ($rel in $extra) {
    $path = Join-Path $root ($rel -replace '/', '\')
    $len = (Get-Item -LiteralPath $path).Length
    $url = "$base/$rel`?override=true"
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel"
}