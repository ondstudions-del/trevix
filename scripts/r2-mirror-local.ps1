# Copia uploads/* desde treviix.app (tu PC) a R2 vía API S3.
# Requiere token R2 «Manage R2 API Tokens» (no OAuth de Cursor).
#
#   $env:TREVIX_R2_ACCESS_KEY = '...'
#   $env:TREVIX_R2_SECRET_KEY = '...'
#   .\scripts\r2-mirror-local.ps1
#
param(
    [string]$SourceBase = 'https://treviix.app/',
    [string]$Manifest = "$PSScriptRoot\r2-uploads-manifest.json",
    [string]$AccountId = '3948520e99c253dbc07a2a7c5edde191',
    [string]$Bucket = 'trevix-media',
    [long]$MaxBytes = 0,
    [int]$Offset = 0,
    [int]$Limit = 0
)

$ErrorActionPreference = 'Stop'
$ak = $env:TREVIX_R2_ACCESS_KEY
$sk = $env:TREVIX_R2_SECRET_KEY
if (-not $ak -or -not $sk) { throw 'Define TREVIX_R2_ACCESS_KEY y TREVIX_R2_SECRET_KEY.' }
if (-not (Test-Path $Manifest)) {
    throw "Falta $Manifest (genera la lista con Hostinger MCP hosting_files_list-website-and-directories, directory=uploads)."
}

function Get-R2PutUrl([string]$Key) {
    $enc = (($Key -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    return "https://$AccountId.r2.cloudflarestorage.com/$Bucket/$enc"
}

function Invoke-R2Put([string]$Key, [byte[]]$Body, [string]$ContentType) {
    $hostName = "$AccountId.r2.cloudflarestorage.com"
    $amzDate = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmss\Z')
    $dateStamp = $amzDate.Substring(0, 8)
    $payloadHash = [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($Body)).Replace('-', '').ToLower()
    $encKey = (($Key -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $canonicalUri = "/$Bucket/$encKey"
    $canonicalHeaders = "content-type:$ContentType`nhost:$hostName`nx-amz-content-sha256:$payloadHash`nx-amz-date:$amzDate`n"
    $signedHeaders = 'content-type;host;x-amz-content-sha256;x-amz-date'
    $canonicalRequest = "PUT`n$canonicalUri`n`n$canonicalHeaders`n$signedHeaders`n$payloadHash"
    $scope = "$dateStamp/auto/s3/aws4_request"
    $stringToSign = "AWS4-HMAC-SHA256`n$amzDate`n$scope`n" + ([BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($canonicalRequest))).Replace('-', '').ToLower())
    function Hmac([byte[]]$Key, [string]$Data) {
        $h = New-Object System.Security.Cryptography.HMACSHA256
        $h.Key = $Key
        return $h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Data))
    }
    $kDate = Hmac ([Text.Encoding]::UTF8.GetBytes("AWS4$sk")) $dateStamp
    $kRegion = Hmac $kDate 'auto'
    $kService = Hmac $kRegion 's3'
    $kSigning = Hmac $kService 'aws4_request'
    $signature = [BitConverter]::ToString((Hmac $kSigning $stringToSign)).Replace('-', '').ToLower()
    $auth = "AWS4-HMAC-SHA256 Credential=$ak/$scope, SignedHeaders=$signedHeaders, Signature=$signature"
  $uri = Get-R2PutUrl $Key
    $req = [System.Net.HttpWebRequest]::Create($uri)
    $req.Method = 'PUT'
    $req.Headers['Authorization'] = $auth
    $req.Headers['x-amz-date'] = $amzDate
    $req.Headers['x-amz-content-sha256'] = $payloadHash
    $req.ContentType = $ContentType
    $req.ContentLength = $Body.Length
    $stream = $req.GetRequestStream()
    $stream.Write($Body, 0, $Body.Length)
    $stream.Close()
    try { [void]$req.GetResponse() } catch {
        if ($_.Exception.Response) { throw "PUT $Key -> $([int]$_.Exception.Response.StatusCode)" }
        throw
    }
}

$doc = Get-Content $Manifest -Raw | ConvertFrom-Json
$items = @($doc.items | Where-Object { $_.type -eq 'file' -and $_.name -notmatch '^\.gitkeep$' })
if ($Offset -gt 0) { $items = $items | Select-Object -Skip $Offset }
if ($Limit -gt 0) { $items = $items | Select-Object -First $Limit }

$ok = 0; $skip = 0; $err = 0
foreach ($it in $items) {
    $rel = ($it.path -replace '\\', '/')
    $key = "uploads/$rel"
    if ($MaxBytes -gt 0 -and [long]$it.size_bytes -gt $MaxBytes) { $skip++; continue }
    $tmp = [System.IO.Path]::GetTempFileName()
    try {
        $url = ($SourceBase.TrimEnd('/') + '/' + $key)
        curl.exe -s -f -o $tmp $url
        $bytes = [System.IO.File]::ReadAllBytes($tmp)
        $ext = [System.IO.Path]::GetExtension($it.name).ToLowerInvariant()
        $ct = switch ($ext) {
            '.webp' { 'image/webp' }
            '.jpg' { 'image/jpeg' }
            '.jpeg' { 'image/jpeg' }
            '.png' { 'image/png' }
            '.gif' { 'image/gif' }
            '.mp4' { 'video/mp4' }
            '.mov' { 'video/quicktime' }
            '.m4a' { 'audio/mp4' }
            '.mp3' { 'audio/mpeg' }
            '.wav' { 'audio/wav' }
            default { 'application/octet-stream' }
        }
        Invoke-R2Put $key $bytes $ct
        $ok++
        Write-Host "OK $key ($($bytes.Length))"
    } catch {
        $err++
        Write-Warning $_.Exception.Message
    } finally {
        Remove-Item -Force $tmp -ErrorAction SilentlyContinue
    }
}
Write-Host "Hecho: $ok subidos, $skip omitidos (tamaño), $err errores."