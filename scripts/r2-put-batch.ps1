# Sube archivos ya descargados en disco a R2 (S3 API).
#   $env:TREVIX_R2_ACCESS_KEY / TREVIX_R2_SECRET_KEY
#   .\\scripts\\r2-put-batch.ps1 -LocalDir C:\\Temp\\trevix-r2-dl -Prefix uploads

param(
    [Parameter(Mandatory)][string]$LocalDir,
    [string]$Prefix = 'uploads',
    [string]$AccountId = '3948520e99c253dbc07a2a7c5edde191',
    [string]$Bucket = 'trevix-media'
)

function Invoke-R2PutLocal {
    param([string]$Key, [byte[]]$Body, [string]$ContentType)
    $ak = $env:TREVIX_R2_ACCESS_KEY; $sk = $env:TREVIX_R2_SECRET_KEY
    if (-not $ak -or -not $sk) { throw 'Define TREVIX_R2_ACCESS_KEY y TREVIX_R2_SECRET_KEY.' }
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
        $h = New-Object System.Security.Cryptography.HMACSHA256; $h.Key = $Key
        return $h.ComputeHash([Text.Encoding]::UTF8.GetBytes($Data))
    }
    $kDate = Hmac ([Text.Encoding]::UTF8.GetBytes("AWS4$sk")) $dateStamp
    $kRegion = Hmac $kDate 'auto'; $kService = Hmac $kRegion 's3'; $kSigning = Hmac $kService 'aws4_request'
    $signature = [BitConverter]::ToString((Hmac $kSigning $stringToSign)).Replace('-', '').ToLower()
    $auth = "AWS4-HMAC-SHA256 Credential=$ak/$scope, SignedHeaders=$signedHeaders, Signature=$signature"
    $uri = "https://$hostName/$Bucket/$encKey"
    $req = [System.Net.HttpWebRequest]::Create($uri)
    $req.Method = 'PUT'; $req.Headers['Authorization'] = $auth
    $req.Headers['x-amz-date'] = $amzDate; $req.Headers['x-amz-content-sha256'] = $payloadHash
    $req.ContentType = $ContentType; $req.ContentLength = $Body.Length
    $s = $req.GetRequestStream(); $s.Write($Body, 0, $Body.Length); $s.Close()
    try { [void]$req.GetResponse() } catch { throw "PUT $Key failed" }
}

function Get-Mime([string]$name) {
    switch ([IO.Path]::GetExtension($name).ToLowerInvariant()) {
        '.webp' { 'image/webp' }; '.jpg' { 'image/jpeg' }; '.jpeg' { 'image/jpeg' }
        '.png' { 'image/png' }; '.gif' { 'image/gif' }; '.mp4' { 'video/mp4' }
        '.mov' { 'video/quicktime' }; '.m4a' { 'audio/mp4' }; '.mp3' { 'audio/mpeg' }
        '.wav' { 'audio/wav' }; default { 'application/octet-stream' }
    }
}

$ok = 0; $err = 0
Get-ChildItem -Path $LocalDir -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($LocalDir.TrimEnd('\').Length + 1) -replace '\\', '/'
    $key = ($Prefix.TrimEnd('/') + '/' + $rel)
    try {
        $bytes = [IO.File]::ReadAllBytes($_.FullName)
        Invoke-R2PutLocal $key $bytes (Get-Mime $_.Name)
        $ok++; Write-Host "OK $key"
    } catch { $err++; Write-Warning $_ }
}
Write-Host "Subidos: $ok errores: $err"