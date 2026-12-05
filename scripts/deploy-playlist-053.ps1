# Listas: portada personalizada (Alpha 3.0.20) + migración 053 vía TUS.
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-052-fresh.json")

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    '_migrate_053.php',
    'database/migrations/053_playlist_cover.sql',
    'app/Models/Playlist.php',
    'app/Services/PlaylistService.php',
    'app/Services/ImageUpload.php',
    'app/Api/Controllers/PlaylistController.php',
    'app/Api/routes.php',
    'app/Api/Present.php',
    'app/Lang/en/v15.php'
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
$token = 'cl053-' + [System.BitConverter]::ToString(
    [System.Security.Cryptography.SHA256]::Create().ComputeHash(
        [Text.Encoding]::UTF8.GetBytes('trevix-playlist-cover-053')
    )
).Replace('-', '').ToLowerInvariant()
$res = curl.exe -sS "https://treviix.app/_migrate_053.php?t=$token"
Write-Host $res
if ($res -notmatch 'DONE') { throw "Migración 053 no completó: $res" }
Write-Host 'DEPLOY 053 OK'