# Verificado: requisitos 500/100/30 invitaciones, vía pago anual, ref en registro.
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
    'app/Models/AppSetting.php',
    'app/Models/User.php',
    'app/Models/VerificationRequest.php',
    'app/Models/VerificationAccess.php',
    'app/Services/VerificationService.php',
    'app/Services/AccountService.php',
    'app/Api/Controllers/AuthController.php',
    'app/Controllers/AuthController.php',
    'app/Views/pages/auth/register.php',
    'app/Views/admin/verification.php',
    '_migrate_062.php',
    'database/migrations/062_verification_invites_paid.sql'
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
$hashBytes = [System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-verification-062'))
$migToken = 'cl062-' + (($hashBytes | ForEach-Object { $_.ToString('x2') }) -join '')
$migUrl = "https://trevix.ond-s.com/_migrate_062.php?t=$migToken"
Write-Host "Migración: $migUrl"
$mig = (curl.exe -s -w "`n%{http_code}" $migUrl)
Write-Host $mig
Write-Host "DEPLOY verification 062 OK"