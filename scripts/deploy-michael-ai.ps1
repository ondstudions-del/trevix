# MICHAEL AI: motor, panel admin, migración 061
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile — renueva TUS (Hostinger) y guarda el JSON." }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$prefix = if ($cfg.prefix) { [string]$cfg.prefix } else { '' }
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    'config/app.php',
    'app/Services/MessageService.php',
    'app/Services/Michael.php',
    'app/Models/MichaelAi.php',
    'app/Controllers/Admin/AdminController.php',
    'app/Controllers/Admin/MichaelAiController.php',
    'app/Views/admin/michael-ai.php',
    'admin/michael-ai.php',
    'database/migrations/061_michael_ai.sql',
    '_migrate_061.php'
)
function Upload-Rel([string]$rel) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $enc = [uri]::EscapeDataString($prefix + $rel).Replace('%2F', '/')
    $url = if ($base -match 'public_html(/trevix)?$' -or $base -match '/tus$') {
        "$base/$enc`?override=true"
    } else {
        "$base/tus/$enc`?override=true"
    }
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' -H 'Content-Length: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel"
}
foreach ($rel in $rels) { Upload-Rel $rel }
Write-Host 'DEPLOY MICHAEL AI OK'
Write-Host 'Migracion: https://treviix.app/_migrate_061.php?t=cl061-b73d87c0f801de94117b51792bf16159d75863c2f1025a6e216ec09deba119b5'
