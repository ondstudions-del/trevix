param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-deploy.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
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

$php = @(
    'app/Api/routes.php',
    'app/Api/Controllers/PetStreakController.php',
    'app/Models/Message.php',
    'app/Models/PetEmote.php',
    'app/Services/PetEmoteService.php'
)
foreach ($f in $php) { Upload-Tus $f }

$emotes = Join-Path $root 'assets\pets\emotes'
Get-ChildItem -LiteralPath $emotes -File | ForEach-Object {
    Upload-Tus ("assets/pets/emotes/" + $_.Name)
}

Upload-Tus '_migrate_071_pet_emotes.php'
Upload-Tus 'database/migrations/071_pet_emotes.sql'
Write-Host 'Deploy pet emotes 4.3.9 OK. Migracion: https://trevix.ond-s.com/_migrate_071_pet_emotes.php?t=cl071-pet-emotes-9a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f8a9b0'