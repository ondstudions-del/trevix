# Publica fix OBS en producción (TUS Hostinger). Ejecutar en PowerShell LOCAL, no en el agente de Cursor.
param(
    [string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json"
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$migrateUrl = 'https://trevix.ond-s.com/_migrate_obs_ingress_062.php?t=cl062-7f0bfe5cc262e544ec5e9e97b6ec2c2f4eb53c53fbb610c658532c0a17f58109'

Write-Host 'TREVIX — publicar fix OBS / LiveKit' -ForegroundColor Cyan
Write-Host ''

if (-not (Test-Path -LiteralPath $SecretsFile)) {
    Write-Host "Falta credenciales TUS: $SecretsFile"
    Write-Host 'En Hostinger: trevix.ond-s.com → Archivos → generar URL TUS (o pide al agente que renueve MCP).'
    Write-Host 'JSON: { tus_base, auth, rest }'
    Write-Host ''
    Write-Host 'Alternativa: sube manualmente a public_html/trevix/:'
    Write-Host "  $root\_migrate_obs_ingress_062.php"
    Write-Host "  $root\app\Services\LiveKitIngress.php"
    Write-Host ''
    Write-Host "Luego abre: $migrateUrl"
    exit 1
}

& (Join-Path $PSScriptRoot 'deploy-obs-ingress-fix.ps1') -SecretsFile $SecretsFile

$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rel = '_migrate_obs_ingress_062.php'
$path = Join-Path $root $rel
$len = (Get-Item -LiteralPath $path).Length
$url = "$base/$rel" + '?override=true'
$c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
$c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
if ($c1 -ne '201' -or $c2 -ne '204') {
    Write-Host "Migrate TUS $c1/$c2 — sube $_migrate_obs_ingress_062.php a mano y abre la URL."
} else {
    Write-Host 'OK _migrate_obs_ingress_062.php'
}

Write-Host ''
Write-Host 'Abrir migración (parcheado en servidor):' -ForegroundColor Green
Write-Host $migrateUrl
Start-Process $migrateUrl