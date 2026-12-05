# Sube el fix OBS/RTMP (LiveKitIngress.php) a trevix.ond-s.com vía TUS.
# Credenciales: Hostinger MCP hosting_files_generate-upload-url (u762375443, trevix.ond-s.com)
# Guardar en %TEMP%\trevix-deploy\tus-onds-trevix-fresh.json (tus_base, auth, rest).
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json")

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile — genera TUS en Hostinger y guarda el JSON." }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$prefix = ''
if ($cfg.PSObject.Properties.Name -contains 'path_prefix') {
    $prefix = [string]$cfg.path_prefix
} elseif ($base -match '/tus/public_html$' -and $prefix -eq '') {
    $prefix = 'trevix/'
}
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    'app/Services/LiveKitIngress.php',
    'app/Services/LiveKitService.php',
    'app/Models/LiveObsStaging.php',
    'app/Models/LiveSession.php',
    'app/Services/TrevixStream/TrevixStreamSettings.php',
    'app/Services/TrevixStream/TrevixStreamService.php',
    'app/Api/Controllers/TrevixStreamController.php',
    'app/Api/Controllers/AppController.php',
    'app/Api/routes.php'
)
foreach ($rel in $rels) {
    $path = Join-Path $root ($rel -replace '/', '\')
    $len = (Get-Item -LiteralPath $path).Length
    $remote = if ($prefix -ne '') { "$prefix$rel" } else { $rel }
    $url = "$base/$remote`?override=true"
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel"
}
Write-Host 'Listo. En la app: OBS → Reintentar.'