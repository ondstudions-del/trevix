# Agora OBS + delegación Trevix Stream (ond-s.com TUS).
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
  'app/Services/Agora/AgoraSettings.php',
  'app/Services/Agora/AgoraObsGateway.php',
  'app/Services/Agora/AgoraObsService.php',
  'app/Services/Agora/DynamicKey/AccessToken.php',
  'app/Services/Agora/DynamicKey/RtcTokenBuilder.php',
  'app/Services/LiveKitService.php',
  'app/Services/TrevixStream/TrevixStreamSettings.php',
  'app/Models/AppSetting.php',
  'app/Controllers/Admin/LiveKitController.php',
  'app/Views/admin/livekit.php',
  'config/agora.credentials.example.php'
)
foreach ($rel in $rels) {
  $path = Join-Path $root ($rel -replace '/', '\')
  $len = (Get-Item -LiteralPath $path).Length
  $url = "$base/$rel" + '?override=true'
  $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
  $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
  if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
  Write-Host "OK $rel"
}
Write-Host 'Agora OBS en producción.'