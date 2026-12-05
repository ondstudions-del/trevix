# Por cada archivo del manifest (<= max bytes), descarga y deja un job para MCP PUT.
param(
    [string]$ManifestPath = "$env:TEMP\trevix-uploads-manifest.json",
    [string]$JobDir = "$env:TEMP\trevix-r2-jobs",
    [long]$MaxBytes = 700000
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $ManifestPath)) { throw "Falta manifest" }
if (Test-Path $JobDir) { Remove-Item -LiteralPath $JobDir -Recurse -Force }
New-Item -ItemType Directory -Path $JobDir | Out-Null
$doc = Get-Content $ManifestPath -Raw | ConvertFrom-Json
$i = 0
foreach ($it in $doc.items) {
    if ($it.path -match '^\.htaccess$|\.gitkeep') { continue }
    if ([long]$it.size_bytes -gt $MaxBytes) { continue }
    $key = 'uploads/' + ($it.path -replace '\\', '/')
    $tmp = Join-Path $JobDir ("dl-$i.tmp")
    curl.exe -s -f -o $tmp "https://treviix.app/$key"
    if (-not (Test-Path $tmp)) { continue }
    $bytes = [IO.File]::ReadAllBytes($tmp)
    Remove-Item $tmp
    $ext = [IO.Path]::GetExtension($it.path).ToLowerInvariant()
    $ct = switch ($ext) {
        '.webp' { 'image/webp' }; '.gif' { 'image/gif' }; '.jpg' { 'image/jpeg' }; '.jpeg' { 'image/jpeg' }
        '.png' { 'image/png' }; '.mp4' { 'video/mp4' }; '.mov' { 'video/quicktime' }
        '.m4a' { 'audio/mp4' }; '.mp3' { 'audio/mpeg' }; '.wav' { 'audio/wav' }; '.txt' { 'text/plain' }
        default { 'application/octet-stream' }
    }
    $job = @{ key = $key; ct = $ct; b64 = [Convert]::ToBase64String($bytes) }
    $job | ConvertTo-Json -Compress | Set-Content -LiteralPath (Join-Path $JobDir ("job-{0:D4}.json" -f $i)) -Encoding UTF8
    $i++
}
Write-Output "JOBS=$i DIR=$JobDir"