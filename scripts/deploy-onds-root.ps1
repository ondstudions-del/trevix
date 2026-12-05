# Sube index.php + .htaccess a public_html/ de ond-s.com (raíz del dominio).
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-root.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile — genera JWT con Hostinger (domain ond-s.com)." }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$map = @{
    'index.php'   = Join-Path $root 'public-ond-s\index.php'
    '.htaccess'   = Join-Path $root 'public-ond-s\.htaccess'
}
foreach ($rel in $map.Keys) {
    $path = $map[$rel]
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $enc = [uri]::EscapeDataString($rel).Replace('%2F', '/')
    $baseTrim = $base.TrimEnd('/')
    $url = "$baseTrim/$enc`?override=true"
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' -H 'Content-Length: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel -> public_html/$rel"
}
Write-Host "DEPLOY ond-s.com root OK — prueba https://ond-s.com/"