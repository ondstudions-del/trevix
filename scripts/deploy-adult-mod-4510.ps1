# OND 4.5.10: moderación +18/explícito, notificaciones new_post, ProfileAlert.
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-adult-4510.json")

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')

$rels = @(
  '_migrate_077.php',
  'app/Models/Post.php',
  'app/Models/User.php',
  'app/Models/Notification.php',
  'app/Models/ProfileAlert.php',
  'app/Models/AuditLog.php',
  'app/Services/Moderation.php',
  'app/Services/PushFeed.php',
  'app/Api/Present.php',
  'app/Api/routes.php',
  'app/Api/Controllers/ModerationController.php'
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
Write-Host 'Adult mod + notif PHP en producción.'
