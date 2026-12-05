# Despliega Trevix Stream (API + motor realtime) a trevix.ond-s.com.
# JWT: hosting_files_generate-upload-url (u762375443, trevix.ond-s.com) → tus-onds-trevix-fresh.json (tus_base sin /public_html).
# Alternativa treviix.app solo si ese árbol es el que sirve la API; si no, las rutas no aparecen en treviix.app/api.
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json")

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$prefix = ''
if ($cfg.PSObject.Properties.Name -contains 'path_prefix') { $prefix = [string]$cfg.path_prefix }
elseif ($base -match '/tus/public_html$') { $prefix = 'trevix/' }
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
  'app/Api/routes.php',
  'app/Api/Controllers/AppController.php',
  'app/Api/Controllers/TrevixStreamController.php',
  'app/Services/TrevixStream/TrevixStreamSettings.php',
  'app/Services/TrevixStream/TrevixStreamService.php',
  'app/Services/LiveKitIngress.php',
  'app/Services/LiveKitService.php',
  'app/Services/LiveKitNotify.php',
  'app/Models/LiveObsStaging.php',
  'app/Models/LiveSession.php',
  'app/Models/Conversation.php',
  'app/Api/Present.php',
  'app/Services/TrevixStream/AdminStats.php',
  'app/Controllers/Admin/LiveKitController.php',
  'app/Controllers/Admin/AdminController.php',
  'app/Views/admin/livekit.php',
  '_migrate_obs_ingress_062.php'
)
foreach ($rel in $rels) {
  $path = Join-Path $root ($rel -replace '/', '\')
  $remote = if ($prefix -ne '') { "$prefix$rel" } else { $rel }
  $len = (Get-Item -LiteralPath $path).Length
  $url = "$base/$remote" + '?override=true'
  $c1 = (curl.exe -s -o NUL -w '%{http_code}' -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url).Trim()
  $c2 = (curl.exe -s -o NUL -w '%{http_code}' -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $url).Trim()
  if ($c1 -ne '201' -or $c2 -ne '204') { throw "FALLO $rel $c1/$c2" }
  Write-Host "OK $rel"
}
Write-Host 'Trevix Stream en producción.'