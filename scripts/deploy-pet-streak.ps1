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
    'app/Api/Controllers/MessageController.php',
    'app/Api/Controllers/PetStreakController.php',
    'app/Models/ConversationPet.php',
    'app/Models/Conversation.php',
    'app/Services/MessageService.php',
    'app/Services/PetStreakService.php'
)
foreach ($f in $php) { Upload-Tus $f }
foreach ($a in @('assets/pets/dragon-egg.glb','assets/pets/baby-dragon.glb','assets/pets/streak-fire.lottie')) { Upload-Tus $a }
Upload-Tus '_migrate_070_pet_streaks.php'
Write-Host 'Deploy pet streak OK. Ejecuta migracion: https://treviix.app/_migrate_070_pet_streaks.php?t=...'