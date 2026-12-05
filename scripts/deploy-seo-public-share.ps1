# SEO + vista publica de contenidos compartidos
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-deploy.json")
$ErrorActionPreference = 'Stop'
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')

function Upload-Tus([string]$rel) {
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

$files = @(
    'app/Middleware/Authenticate.php',
    'app/Services/CommunityService.php',
    'app/Services/Seo.php',
    'app/Controllers/Controller.php',
    'app/Controllers/PostController.php',
    'app/Controllers/ProfileController.php',
    'app/Controllers/CommunityController.php',
    'app/Controllers/MusicController.php',
    'app/Controllers/SeoController.php',
    'app/Views/partials/head.php',
    'app/Views/partials/guest-cta.php',
    'app/Views/layouts/app.php',
    'app/Views/pages/post.php',
    'app/Views/pages/profile.php',
    'app/Views/pages/community.php',
    'app/Views/pages/song.php',
    'robots.php',
    'sitemap.php',
    '.htaccess'
)
foreach ($f in $files) { Upload-Tus $f }
Write-Host 'DEPLOY SEO + public share OK'