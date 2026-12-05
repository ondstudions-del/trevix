# Actualiza _gateway.php en treviix.app + robots.txt en árbol TREVIX
param(
    [string]$GatewaySecrets = "$env:TEMP\trevix-deploy\tus-treviix-gateway-now.json",
    [string]$TrevixSecrets = "$env:TEMP\trevix-deploy\tus-onds-trevix-deploy.json"
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

function Upload-Tus([string]$base, [string]$auth, [string]$rest, [string]$key, [string]$localPath) {
    $len = (Get-Item -LiteralPath $localPath).Length
    $enc = [uri]::EscapeDataString($key).Replace('%2F', '/')
    $url = "$base/$enc`?override=true"
    $h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$localPath" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $key $c1/$c2" }
    Write-Host "OK $key"
}

$gw = Get-Content -LiteralPath $GatewaySecrets -Raw | ConvertFrom-Json
Upload-Tus ([string]$gw.tus_base) ([string]$gw.auth) ([string]$gw.rest) '_gateway.php' (Join-Path $root '_gateway.php')

$tx = Get-Content -LiteralPath $TrevixSecrets -Raw | ConvertFrom-Json
Upload-Tus ([string]$tx.tus_base) ([string]$tx.auth) ([string]$tx.rest) 'robots.txt' (Join-Path $root 'robots.txt')
Write-Host 'DEPLOY gateway SEO OK'