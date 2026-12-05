<?php
declare(strict_types=1);

namespace Trevix\Services;

use RuntimeException;

/** Cliente S3-compatible mínimo para Cloudflare R2 (sin dependencias Composer). */
final class R2Client
{
    private readonly string $host;

    public function __construct(
        private readonly string $accessKeyId,
        private readonly string $secretAccessKey,
        private readonly string $accountId,
        private readonly string $bucket,
    ) {
        $this->host = $accountId . '.r2.cloudflarestorage.com';
    }

    public function putFile(string $key, string $localPath, string $contentType): void
    {
        $size = filesize($localPath);
        if ($size === false) {
            throw new RuntimeException('No se pudo leer tamaño del archivo.');
        }
        if ($size > 8 * 1024 * 1024) {
            $this->signedUploadStream('PUT', $key, $localPath, $contentType, $size);
            return;
        }
        $body = file_get_contents($localPath);
        if ($body === false) {
            throw new RuntimeException('No se pudo leer el archivo local.');
        }
        $this->signedRequest('PUT', $key, $body, [
            'content-type' => $contentType,
            'x-amz-content-sha256' => hash('sha256', $body),
        ]);
    }

    public function deleteObject(string $key): void
    {
        $this->signedRequest('DELETE', $key, '', [
            'x-amz-content-sha256' => hash('sha256', ''),
        ]);
    }

    public function copyObject(string $sourceKey, string $destKey): void
    {
        $source = $this->bucket . '/' . ltrim($sourceKey, '/');
        $this->signedRequest('PUT', $destKey, '', [
            'x-amz-copy-source' => '/' . $source,
            'x-amz-content-sha256' => hash('sha256', ''),
        ]);
    }

    private function signedUploadStream(string $method, string $key, string $localPath, string $contentType, int $size): void
    {
        $this->signedRequest($method, $key, '', [
            'content-type' => $contentType,
            'x-amz-content-sha256' => 'UNSIGNED-PAYLOAD',
        ], $localPath, $size);
    }

    /** @param array<string, string> $extraHeaders lower-case keys */
    private function signedRequest(string $method, string $key, string $body, array $extraHeaders, ?string $streamPath = null, ?int $streamSize = null): void
    {
        $key = ltrim(str_replace('\\', '/', $key), '/');
        $encoded = implode('/', array_map('rawurlencode', explode('/', $key)));
        $canonicalUri = '/' . $this->bucket . '/' . $encoded;

        $amzDate = gmdate('Ymd\THis\Z');
        $dateStamp = substr($amzDate, 0, 8);
        $payloadHash = $extraHeaders['x-amz-content-sha256'] ?? hash('sha256', $body);

        $headers = [
            'host' => $this->host,
            'x-amz-content-sha256' => $payloadHash,
            'x-amz-date' => $amzDate,
        ];
        foreach ($extraHeaders as $name => $value) {
            $headers[strtolower($name)] = $value;
        }

        ksort($headers);
        $canonicalHeaders = '';
        $signedHeaderNames = [];
        foreach ($headers as $name => $value) {
            $canonicalHeaders .= strtolower($name) . ':' . trim($value) . "\n";
            $signedHeaderNames[] = strtolower($name);
        }
        sort($signedHeaderNames);
        $signedHeaders = implode(';', $signedHeaderNames);

        $canonicalRequest = implode("\n", [
            $method,
            $canonicalUri,
            '',
            $canonicalHeaders,
            $signedHeaders,
            $payloadHash,
        ]);

        $credentialScope = $dateStamp . '/auto/s3/aws4_request';
        $stringToSign = implode("\n", [
            'AWS4-HMAC-SHA256',
            $amzDate,
            $credentialScope,
            hash('sha256', $canonicalRequest),
        ]);

        $signingKey = $this->signingKey($dateStamp);
        $signature = hash_hmac('sha256', $stringToSign, $signingKey);

        $authorization = sprintf(
            'AWS4-HMAC-SHA256 Credential=%s/%s, SignedHeaders=%s, Signature=%s',
            $this->accessKeyId,
            $credentialScope,
            $signedHeaders,
            $signature
        );

        $curlHeaders = [];
        foreach ($headers as $name => $value) {
            $curlHeaders[] = $name . ': ' . $value;
        }
        $curlHeaders[] = 'Authorization: ' . $authorization;

        $url = 'https://' . $this->host . $canonicalUri;
        $ch = curl_init($url);
        if ($ch === false) {
            throw new RuntimeException('curl no disponible.');
        }
        $opts = [
            CURLOPT_CUSTOMREQUEST => $method,
            CURLOPT_HTTPHEADER => $curlHeaders,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 7200,
        ];
        if ($streamPath !== null && $streamSize !== null) {
            $fh = fopen($streamPath, 'rb');
            if ($fh === false) {
                throw new RuntimeException('No se pudo abrir archivo para subir.');
            }
            $opts[CURLOPT_UPLOAD] = true;
            $opts[CURLOPT_INFILE] = $fh;
            $opts[CURLOPT_INFILESIZE] = $streamSize;
            $curlHeaders[] = 'Content-Length: ' . $streamSize;
            $opts[CURLOPT_HTTPHEADER] = $curlHeaders;
        } else {
            $opts[CURLOPT_POSTFIELDS] = $body !== '' ? $body : null;
            $opts[CURLOPT_HTTPHEADER] = $curlHeaders;
        }
        curl_setopt_array($ch, $opts);
        $response = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $err = curl_error($ch);
        if (isset($fh) && is_resource($fh)) {
            fclose($fh);
        }
        curl_close($ch);

        if ($response === false) {
            throw new RuntimeException('R2: ' . ($err ?: 'error de red'));
        }
        if ($code < 200 || $code >= 300) {
            throw new RuntimeException('R2 HTTP ' . $code . ': ' . substr((string) $response, 0, 240));
        }
    }

    private function signingKey(string $dateStamp): string
    {
        $kDate = hash_hmac('sha256', $dateStamp, 'AWS4' . $this->secretAccessKey, true);
        $kRegion = hash_hmac('sha256', 'auto', $kDate, true);
        $kService = hash_hmac('sha256', 's3', $kRegion, true);
        return hash_hmac('sha256', 'aws4_request', $kService, true);
    }
}