# OND 4.5.13: config comunidad (guardar/selección) + verificación comunidad/grupo.
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-comm-4513.json")

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')

$rels = @(
  '_migrate_078.php',
  'app/Models/Community.php',
  'app/Models/Conversation.php',
  'app/Models/Group.php',
  'app/Models/EntityVerificationRequest.php',
  'app/Services/CommunityService.php',
  'app/Services/EntityVerificationService.php',
  'app/Services/Moderation.php',
  'app/Api/Present.php',
  'app/Api/routes.php',
  'app/Api/Controllers/CommunityController.php',
  'app/Api/Controllers/GroupController.php',
  'app/Api/Controllers/ModerationController.php',
  'config/app.php'
)

foreach ($rel in $rels) {
  $path = Join-Path $root ($rel -replace '/', '\')
  if (-not (Test-Path -LiteralPath $path)) { throw "Falta $path" }
  $len = (Get-Item -LiteralPath $path).Length
  $url = "$base/$rel" + '?override=true'
  $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
  $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
  if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
  Write-Host "OK $rel"
}
Write-Host 'Comm settings + entity verification PHP en produccion.'
Write-Host 'Migracion: https://trevix.ond-s.com/_migrate_078.php?t=cl078-1fc5212b702a80c4ffa89675e2b7da2c795d38e71257ea7828be511be743ad95'
