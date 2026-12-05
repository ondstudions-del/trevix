# Sube un lote JSON a R2 usando la API Cloudflare (token en env CLOUDFLARE_API_TOKEN o MCP).
param([Parameter(Mandatory)][string]$BatchJsonPath)
$items = Get-Content -LiteralPath $BatchJsonPath -Raw | ConvertFrom-Json
if (-not $items) { throw 'Lote vacío' }
# Impresión para que el agente invoque user-cloudflare execute con estas claves (sin base64 en log).
$items | ForEach-Object { $_.PSObject.Properties.Remove('b64') }
$keys = @($items | ForEach-Object { $_.key })
Write-Output "KEYS=$($keys -join ',')"
Write-Output "BATCH=$BatchJsonPath"