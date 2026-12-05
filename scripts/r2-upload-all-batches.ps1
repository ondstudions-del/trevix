# Sube todos los batch-*.json a R2 (Cloudflare REST PUT). Token en archivo local, no en repo.
param(
    [string]$TokenFile = "$env:TEMP\trevix-deploy\cf-r2-token.txt",
    [string[]]$BatchDirs = @(
        "$env:TEMP\trevix-r2-batches-small",
        "$env:TEMP\trevix-r2-batches"
    )
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $TokenFile)) { throw "Falta token: $TokenFile" }
$env:CLOUDFLARE_API_TOKEN = (Get-Content -LiteralPath $TokenFile -Raw).Trim()
$script = Join-Path $PSScriptRoot 'r2-put-batch-curl.ps1'
$totalOk = 0; $totalErr = 0; $batches = 0
foreach ($dir in $BatchDirs) {
    if (-not (Test-Path $dir)) { continue }
    Get-ChildItem -LiteralPath $dir -Filter 'batch-*.json' | Sort-Object Name | ForEach-Object {
        $batches++
        & $script -BatchPath $_.FullName
    }
}
Write-Host "BATCHES_RUN=$batches"