# Hotfix panel: AdminController (Input duplicado), cola untitled, restore 067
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

function Upload-Tus([string]$rel) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $key = $prefix + $rel
    $enc = [uri]::EscapeDataString($key).Replace('%2F', '/')
    $url = "$base/$enc`?override=true"
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $key $c1/$c2" }
    Write-Host "OK $key"
}

Upload-Tus 'app/Api/Controllers/AdminController.php'
Upload-Tus 'app/Api/routes.php'
Upload-Tus 'app/Models/Song.php'
Upload-Tus 'app/Services/MusicService.php'
Upload-Tus '_migrate_067_restore_untitled_queue.php'
Write-Host 'DEPLOY hotfix 067 OK'