# Migra manifest → R2 con boto3 (claves S3 en variables de entorno).
param(
    [string]$ManifestPath = "$env:TEMP\trevix-uploads-manifest.json"
)
$ErrorActionPreference = 'Stop'
$tList = 'cl064-r2-list-' + [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-r2-list-064'))).Replace('-', '').ToLower()
if (-not (Test-Path $ManifestPath)) {
    curl.exe -sL "https://treviix.app/bin/list-uploads-manifest.php?t=$tList" -o $ManifestPath
}
py -3 -m pip install -q boto3 2>$null
py -3 (Join-Path $PSScriptRoot 'r2-migrate-python.py')