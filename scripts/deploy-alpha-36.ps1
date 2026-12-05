# Alpha 3.6 · OBS: transcodificación RTMP, prepare + overlay browser source.
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-alpha-36-fresh.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile — genera TUS con Hostinger para trevix.ond-s.com" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    'app/Services/LiveKitIngress.php',
    'app/Services/LiveKitService.php',
    'app/Models/LiveSession.php',
    'app/Models/LiveObsStaging.php',
    'app/Models/Gift.php',
    'app/Api/Controllers/LiveKitController.php',
    'app/Api/routes.php',
    'live-obs-overlay.php',
    '_migrate_055.php',
    'database/migrations/055_live_obs_overlay.sql'
)
foreach ($rel in $rels) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $enc = [uri]::EscapeDataString($rel).Replace('%2F', '/')
    $url = if ($base -match 'public_html(/trevix)?$' -or $base -match '/tus$') {
        "$base/$enc`?override=true"
    } else {
        "$base/tus/$enc`?override=true"
    }
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel"
}
$token = 'cl055-' + [System.BitConverter]::ToString(
    [System.Security.Cryptography.SHA256]::Create().ComputeHash(
        [Text.Encoding]::UTF8.GetBytes('trevix-live-obs-overlay-055')
    )
).Replace('-', '').ToLowerInvariant()
$res = curl.exe -sS "https://treviix.app/_migrate_055.php?t=$token"
Write-Host $res
if ($res -notmatch 'DONE') { throw "Migración 055 no completó: $res" }
Write-Host 'DEPLOY Alpha 3.6 OK'