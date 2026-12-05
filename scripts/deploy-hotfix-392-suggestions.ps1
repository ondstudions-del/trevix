# Avisos periódicos de sugerencias (amistad + comunidades) + migración 060.
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-alpha-385-fresh.json")
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $SecretsFile)) { throw "Falta $SecretsFile" }
$cfg = Get-Content -LiteralPath $SecretsFile -Raw | ConvertFrom-Json
$root = Split-Path $PSScriptRoot -Parent
$base = [string]$cfg.tus_base
$prefix = if ($cfg.prefix) { [string]$cfg.prefix } else { '' }
$auth = [string]$cfg.auth
$rest = [string]$cfg.rest
$h = @('-H', "X-Auth: $auth", '-H', "X-Auth-Rest: $rest", '-H', 'Tus-Resumable: 1.0.0')
$rels = @(
    'app/Models/User.php',
    'app/Models/Notification.php',
    'app/Services/SettingsService.php',
    'app/Services/SuggestionPushService.php',
    'app/Api/Present.php',
    'app/Controllers/SettingsController.php',
    'app/Lang/en/messages.php',
    '_migrate_060.php',
    '_cron_suggestion_push.php',
    'database/migrations/060_suggestion_push.sql'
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
$tok = 'cl060-' + [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-suggestion-push-060'))).Replace('-', '').ToLower()
Write-Host "Migración: https://treviix.app/_migrate_060.php?t=$tok"
Write-Host "Cron diario: https://treviix.app/_cron_suggestion_push.php?t=$tok"
Write-Host "DEPLOY hotfix 3.9.2 suggestions OK"