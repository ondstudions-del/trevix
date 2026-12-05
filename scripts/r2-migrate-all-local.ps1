# Descarga todos los uploads/ desde treviix.app y sube a R2 (requiere claves S3).
# Genera manifest desde el servidor si no existe.
param(
    [string]$Manifest = "$PSScriptRoot\r2-uploads-manifest.json",
    [string]$DownloadDir = "$env:TEMP\trevix-r2-dl",
    [int]$MaxBytes = 0
)

$ErrorActionPreference = 'Stop'
$tList = 'cl064-r2-list-' + [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-r2-list-064'))).Replace('-', '').ToLower()
if (-not (Test-Path $Manifest)) {
    Write-Host "Descargando manifest desde producción..."
    $json = curl.exe -sL "https://treviix.app/bin/list-uploads-manifest.php?t=$tList"
    if ($json.Length -lt 20) { throw 'No se pudo leer list-uploads-manifest.php (súbelo al servidor primero).' }
    Set-Content -LiteralPath $Manifest -Value $json -Encoding UTF8
}
New-Item -ItemType Directory -Force -Path $DownloadDir | Out-Null
$doc = Get-Content $Manifest -Raw | ConvertFrom-Json
$items = @($doc.items)
Write-Host "Archivos: $($items.Count)"
foreach ($it in $items) {
    $rel = ($it.path -replace '\\', '/')
    $key = "uploads/$rel"
    if ($MaxBytes -gt 0 -and [long]$it.size_bytes -gt $MaxBytes) { continue }
    $dest = Join-Path $DownloadDir $rel
    $dir = Split-Path $dest -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    if (-not (Test-Path $dest)) {
        curl.exe -s -f -o $dest "https://treviix.app/$key"
    }
}
& "$PSScriptRoot\r2-put-batch.ps1" -LocalDir $DownloadDir -Prefix uploads
Write-Host 'Migración local → R2 terminada.'