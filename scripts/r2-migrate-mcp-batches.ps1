# Prepara lotes JSON (base64) para subir a R2 vía Cloudflare API (Cursor MCP execute).
# Uso interno del agente; no imprime secretos.
param(
    [string]$ManifestPath = "$env:TEMP\trevix-uploads-manifest.json",
    [string]$BatchDir = "$env:TEMP\trevix-r2-batches",
    [int]$MaxFileBytes = 1500000,
    [int]$FilesPerBatch = 8
)

$ErrorActionPreference = 'Stop'
$tList = 'cl064-r2-list-' + [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('trevix-r2-list-064'))).Replace('-', '').ToLower()
if (-not (Test-Path $ManifestPath)) {
    curl.exe -sL "https://treviix.app/bin/list-uploads-manifest.php?t=$tList" -o $ManifestPath
}
$doc = Get-Content $ManifestPath -Raw | ConvertFrom-Json
if (Test-Path $BatchDir) { Remove-Item -LiteralPath $BatchDir -Recurse -Force }
New-Item -ItemType Directory -Path $BatchDir | Out-Null

function Get-Mime([string]$name) {
    switch ([IO.Path]::GetExtension($name).ToLowerInvariant()) {
        '.webp' { 'image/webp' }; '.gif' { 'image/gif' }; '.jpg' { 'image/jpeg' }; '.jpeg' { 'image/jpeg' }
        '.png' { 'image/png' }; '.mp4' { 'video/mp4' }; '.mov' { 'video/quicktime' }
        '.m4a' { 'audio/mp4' }; '.mp3' { 'audio/mpeg' }; '.wav' { 'audio/wav' }; '.txt' { 'text/plain' }
        default { 'application/octet-stream' }
    }
}

$batch = @(); $batchIdx = 0; $skipped = 0
foreach ($it in $doc.items) {
    if ($it.path -match '^\.htaccess$|\.gitkeep') { continue }
    if ([long]$it.size_bytes -gt $MaxFileBytes) { $skipped++; continue }
    $key = 'uploads/' + ($it.path -replace '\\', '/')
    $tmp = [IO.Path]::GetTempFileName()
    try {
        curl.exe -s -f -o $tmp "https://treviix.app/$key"
        $bytes = [IO.File]::ReadAllBytes($tmp)
        $batch += @{ key = $key; ct = (Get-Mime $it.path); b64 = [Convert]::ToBase64String($bytes) }
        if ($batch.Count -ge $FilesPerBatch) {
            $out = Join-Path $BatchDir ("batch-{0:D3}.json" -f $batchIdx)
            $batch | ConvertTo-Json -Compress | Set-Content -LiteralPath $out -Encoding UTF8
            $batchIdx++; $batch = @()
        }
    } catch { Write-Warning "skip $key" }
    finally { Remove-Item -Force $tmp -ErrorAction SilentlyContinue }
}
if ($batch.Count -gt 0) {
    $out = Join-Path $BatchDir ("batch-{0:D3}.json" -f $batchIdx)
    $batch | ConvertTo-Json -Compress | Set-Content -LiteralPath $out -Encoding UTF8
    $batchIdx++
}
Write-Output (@{ batches = $batchIdx; skippedLarge = $skipped; dir = $BatchDir } | ConvertTo-Json -Compress)