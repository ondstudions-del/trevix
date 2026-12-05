# Capa R2 en PHP (sin credenciales; config/r2.credentials.php solo en servidor).
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile (genera JWT Hostinger MCP)." }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$prefix = if ($cfg.prefix) { [string]$cfg.prefix } else { '' }
$auth = [string]$cfg.auth.Trim()
$rest = [string]$cfg.rest.Trim()
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    'app/Core/Config.php',
    'app/Helpers/functions.php',
    'app/Services/R2Client.php',
    'app/Services/ObjectStorage.php',
    'app/Services/R2ApiClient.php',
    'app/Services/MediaUpload.php',
    'app/Services/ImageUpload.php',
    'app/Services/AudioUpload.php',
    'app/Services/VoiceUpload.php',
    'config/app.php',
    'config/r2.credentials.php.example',
    'bin/mirror-uploads-to-r2.php',
    'bin/list-uploads-manifest.php',
    '_r2_smoke.php',
    '_migrate_r2_mirror.php',
    '_purge_local_uploads_r2.php',
    'docs/R2_CLOUDFLARE.md'
)
foreach ($rel in $rels) {
    $path = Join-Path $root ($rel -replace '/', '\')
    $len = (Get-Item $path).Length
    $enc = [uri]::EscapeDataString($prefix + $rel).Replace('%2F', '/')
    $url = if ($base -match 'public_html(/trevix)?$' -or $base -match '/tus$') { "$base/$enc`?override=true" } else { "$base/tus/$enc`?override=true" }
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel"
}
Write-Host 'DEPLOY R2 storage PHP OK — crea config/r2.credentials.php en el servidor.'