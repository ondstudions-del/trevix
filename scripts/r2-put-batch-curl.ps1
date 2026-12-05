# PUT de un lote a R2 vía API Cloudflare REST (requiere CLOUDFLARE_API_TOKEN con R2 Write).
param(
    [Parameter(Mandatory)][string]$BatchPath,
    [string]$AccountId = '3948520e99c253dbc07a2a7c5edde191',
    [string]$Bucket = 'trevix-media'
)
$tok = $env:CLOUDFLARE_API_TOKEN
if (-not $tok) { throw 'Define CLOUDFLARE_API_TOKEN (token cuenta con R2 Object Write).' }
$items = Get-Content -LiteralPath $BatchPath -Raw | ConvertFrom-Json
$ok = 0; $err = 0
foreach ($it in $items) {
    $key = [string]$it.key
    $segments = ($key -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }
    $enc = $segments -join '/'
    $url = "https://api.cloudflare.com/client/v4/accounts/$AccountId/r2/buckets/$Bucket/objects/$enc"
    $bytes = [Convert]::FromBase64String([string]$it.b64)
    $tmp = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllBytes($tmp, $bytes)
        $code = (curl.exe -s -o NUL -w '%{http_code}' -X PUT $url `
            -H "Authorization: Bearer $tok" `
            -H "Content-Type: $($it.ct)" `
            --data-binary "@$tmp").Trim()
        if ($code -ge 200 -and $code -lt 300) { $ok++ } else { $err++; Write-Warning "$key HTTP $code" }
    } finally { Remove-Item -Force $tmp -ErrorAction SilentlyContinue }
}
Write-Host "batch $(Split-Path $BatchPath -Leaf): ok=$ok err=$err"