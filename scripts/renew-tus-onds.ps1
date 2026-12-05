# Renueva JWT TUS para public_html/trevix (producción OND-S).
# Requiere Hostinger MCP o pegar credenciales en el File Manager (treviix.app → public_html → trevix).
param(
    [string]$OutFile = "$env:TEMP\trevix-deploy\tus-onds-trevix-fresh.json",
    [Parameter(Mandatory)] [string]$TusBase,
    [Parameter(Mandatory)] [string]$Auth,
    [Parameter(Mandatory)] [string]$Rest,
    [string]$Prefix = 'trevix/'
)
$ErrorActionPreference = 'Stop'
$dir = Split-Path $OutFile -Parent
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
@{
    tus_base = $TusBase
    prefix   = $Prefix
    auth     = $Auth.Trim()
    rest     = $Rest.Trim()
} | ConvertTo-Json | Set-Content -LiteralPath $OutFile -Encoding utf8
Write-Host "Guardado $OutFile"