# Configura R2 en producción y dispara la migración de uploads/.
# No commitea credenciales. Ejecuta desde PowerShell interactivo.
param(
    [string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-r2.json",
    [string]$AccessKey = '',
    [string]$SecretKey = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (-not $AccessKey) { $AccessKey = Read-Host 'R2 Access Key ID (Dashboard → R2 → Manage R2 API Tokens)' }
if (-not $SecretKey) { $SecretKey = Read-Host 'R2 Secret Access Key' -AsSecureString | ForEach-Object { [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($_)) } }

$credPath = "$env:TEMP\trevix-deploy\r2.credentials.php"
@(
    '<?php',
    'declare(strict_types=1);',
    'return [',
    "    'app' => [",
    "        'storage' => [",
    "            'driver' => 'r2',",
    "            'cdn_url' => 'https://pub-5d48b7414e684f979a58ffcd613ff0ae.r2.dev',",
    "            'remove_local_after_sync' => true,",
    "            'strict' => false,",
    "            'r2' => [",
    "                'account_id' => '3948520e99c253dbc07a2a7c5edde191',",
    "                'bucket' => 'trevix-media',",
    "                'api_token' => '',",
    "                'access_key_id' => '$AccessKey',",
    "                'secret_access_key' => '$SecretKey',",
    "                'public_base_url' => '',",
    '            ],',
    '        ],',
    '    ],',
    '];'
) | Set-Content -LiteralPath $credPath -Encoding UTF8

if (-not (Test-Path $SecretsFile)) {
    throw "Falta TUS JWT: $SecretsFile (Hostinger hosting_files_generate-upload-url)."
}
& "$PSScriptRoot\deploy-r2-storage.ps1" -SecretsFile $SecretsFile | Out-Null

$cfg = Get-Content $SecretsFile -Raw | ConvertFrom-Json
$h = @('-H', "X-Auth: $($cfg.auth)", '-H', "X-Auth-Rest: $($cfg.rest)", '-H', 'Tus-Resumable: 1.0.0')
$len = (Get-Item $credPath).Length
$url = "$($cfg.tus_base)/config/r2.credentials.php?override=true"
curl.exe -s -o NUL -w "%{http_code}" -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $url | Out-Null
$code = (curl.exe -s -o NUL -w "%{http_code}" -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$credPath" $url).Trim()
if ($code -ne '204') { throw "No se pudo subir r2.credentials.php ($code)" }
Write-Host 'OK credenciales en servidor.'

$helpers = @('_r2_smoke.php', '_migrate_r2_mirror.php', 'bin/list-uploads-manifest.php')
foreach ($rel in $helpers) {
    $path = Join-Path $root ($rel -replace '/', '\')
    if (-not (Test-Path $path)) { continue }
    $len = (Get-Item $path).Length
    $u = "$($cfg.tus_base)/$rel`?override=true"
    curl.exe -s -o NUL -X POST @h -H "Upload-Length: $len" -H 'Upload-Offset: 0' $u | Out-Null
    curl.exe -s -o NUL -X PATCH @h -H 'Upload-Offset: 0' -H 'Content-Type: application/offset+octet-stream' --data-binary "@$path" $u | Out-Null
    Write-Host "OK $rel"
}

$tSmoke = 'cl064-r2-smoke-' + [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-r2-smoke'))).Replace('-', '').ToLower()
$smoke = curl.exe -sL "https://treviix.app/_r2_smoke.php?t=$tSmoke"
Write-Host "Smoke: $smoke"
if ($smoke -notmatch '^OK mirrored') { throw 'Smoke R2 falló; revisa claves.' }

$tMir = 'cl064-r2-' + [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-r2-mirror-064'))).Replace('-', '').ToLower()
$offset = 0
$limit = 40
do {
    $out = curl.exe -sL "https://treviix.app/_migrate_r2_mirror.php?t=$tMir&offset=$offset&limit=$limit"
    Write-Host $out
    if ($out -match 'MORE offset=(\d+)') { $offset = [int]$Matches[1] } else { break }
} while ($true)

Write-Host 'Migración lanzada. Cuando R2 tenga ~270 objetos, activa remove_local_after_sync en config.'