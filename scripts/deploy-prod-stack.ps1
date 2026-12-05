# Despliegue conjunto: IX + Trevix Stream (llamadas, live).
param([string]$SecretsFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json")
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'deploy-ix.ps1') -SecretsFile $SecretsFile
& (Join-Path $PSScriptRoot 'deploy-trevix-stream.ps1') -SecretsFile $SecretsFile
Write-Host 'Stack IX + Stream en producción.'