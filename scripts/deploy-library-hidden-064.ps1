# Retiro solo biblioteca + migración 064
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-deploy.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$prefix = if ($cfg.prefix) { [string]$cfg.prefix } else { 'trevix/' }
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    '_migrate_064.php',
    'database/migrations/064_song_library_hidden.sql',
    'app/Models/Song.php',
    'app/Services/Moderation.php',
    'app/Services/MusicService.php',
    'app/Views/admin/music.php'
)
foreach ($rel in $rels) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $enc = [uri]::EscapeDataString($prefix + $rel).Replace('%2F', '/')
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
$t = 'cl064-' + [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-library-hidden-064'))).Replace('-', '').ToLower()
$urlM = "https://treviix.app/_migrate_064.php?t=$t"
Write-Host "Migración: $urlM"
$m = (curl.exe -s -w "`n%{http_code}" $urlM).Trim() -split "`n"
Write-Host ($m -join "`n")
Write-Host 'DEPLOY library_hidden 064 OK'