# Portal OND-S (ond-s.com + onds.php en TREVIX).
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    'config/app.php',
    'app/Helpers/functions.php',
    'app/Models/Post.php',
    'app/Models/OndsSiteStats.php',
    'app/Services/OndsSiteService.php',
    'app/Controllers/OndsSiteController.php',
    'app/bootstrap.php',
    'app/Views/layouts/onds.php',
    'app/Views/partials/onds-head.php',
    'app/Views/partials/onds-post-card.php',
    'app/Views/pages/onds-site.php',
    'assets/css/onds.css',
    'assets/js/onds.js',
    'assets/xsl/onds-sitemap.xsl',
    'assets/img/ond-og.svg',
    'assets/img/onds-icon.svg',
    'assets/img/onds-icon.png',
    'assets/img/onds-favicon.svg',
    'onds.php',
    'onds-home.php',
    'onds-sitemap.php',
    'onds-robots.php',
    '_migrate_063.php',
    '_onds_prune_public.php',
    '_onds_install_root.php',
    'onds-root-bootstrap/index.php',
    'onds-root-bootstrap/.htaccess',
    'database/migrations/063_onds_site_stats.sql'
)
foreach ($rel in $rels) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
    $len = (Get-Item -LiteralPath $path).Length
    $enc = [uri]::EscapeDataString($rel).Replace('%2F', '/')
    $url = "$base/$enc`?override=true"
    $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
    $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
    if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
    Write-Host "OK $rel"
}
$hashBytes = [System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-onds-site-063'))
$migToken = 'cl063-' + (($hashBytes | ForEach-Object { $_.ToString('x2') }) -join '')
Write-Host "Migración: https://trevix.ond-s.com/_migrate_063.php?t=$migToken"
$mig = (curl.exe -s -w "`n%{http_code}" "https://trevix.ond-s.com/_migrate_063.php?t=$migToken")
Write-Host $mig
Write-Host "Vista previa: https://treviix.app/onds.php"
Write-Host "Raíz ond-s.com: copia public-ond-s/index.php + .htaccess a public_html (ver public-ond-s/README.md)"
Write-Host "DEPLOY OND-S portal OK"