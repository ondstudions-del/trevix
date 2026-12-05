<?php
declare(strict_types=1);

namespace Trevix\Services;

use RuntimeException;

/** R2 mediante la API REST de Cloudflare (token de cuenta, sin claves S3). */
final class R2ApiClient
{
    public function __construct(
        private readonly string $apiToken,
        private readonly string $accountId,
        private readonly string $bucket,
    ) {}

    public function putFile(string $key, string $localPath, string $contentType): void
    {
        $size = filesize($localPath);
        if ($size === false) {
            throw new RuntimeException('No se pudo leer tamaño del archivo.');
        }
        if ($size > 8 * 1024 * 1024) {
            $this->requestUploadFile($this->objectPath($key), $localPath, $contentType, $size);
            return;
        }
        $body = file_get_contents($localPath);
        if ($body === false) {
            throw new RuntimeException('No se pudo leer el archivo local.');
        }
        $this->request('PUT', $this->objectPath($key), $body, $contentType);
    }

    public function deleteObject(string $key): void
    {
        $this->request('DELETE', $this->objectPath($key), '', 'application/octet-stream');
    }

    public function copyObject(string $sourceKey, string $destKey): void
    {
        $body = $this->request('GET', $this->objectPath($sourceKey), '', 'application/octet-stream', true);
        if (!is_string($body) || $body === '') {
            throw new RuntimeException('No se pudo leer el origen para copiar.');
        }
        $tmp = tempnam(sys_get_temp_dir(), 'r2cp');
        if ($tmp === false) {
            throw new RuntimeException('No se pudo crear archivo temporal.');
        }
        try {
            file_put_contents($tmp, $body);
            $this->putFile($destKey, $tmp, 'application/octet-stream');
        } finally {
            @unlink($tmp);
        }
    }

    private function objectPath(string $key): string
    {
        $segments = array_map('rawurlencode', explode('/', ltrim(str_replace('\\', '/', $key), '/')));
        return '/accounts/' . $this->accountId . '/r2/buckets/' . rawurlencode($this->bucket) . '/objects/' . implode('/', $segments);
    }

    private function requestUploadFile(string $path, string $localPath, string $contentType, int $size): void
    {
        $url = 'https://api.cloudflare.com/client/v4' . $path;
        $fh = fopen($localPath, 'rb');
        if ($fh === false) {
            throw new RuntimeException('No se pudo abrir archivo para subir.');
        }
        $ch = curl_init($url);
        if ($ch === false) {
            fclose($fh);
            throw new RuntimeException('curl no disponible.');
        }
        curl_setopt_array($ch, [
            CURLOPT_CUSTOMREQUEST => 'PUT',
            CURLOPT_HTTPHEADER => [
                'Authorization: Bearer ' . $this->apiToken,
                'Content-Type: ' . $contentType,
                'Content-Length: ' . $size,
            ],
            CURLOPT_UPLOAD => true,
            CURLOPT_INFILE => $fh,
            CURLOPT_INFILESIZE => $size,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 7200,
        ]);
        $response = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);
        fclose($fh);
        if ($response === false) {
            throw new RuntimeException('R2 API: error de red en subida grande');
        }
        if ($code < 200 || $code >= 300) {
            throw new RuntimeException('R2 API HTTP ' . $code . ': ' . substr((string) $response, 0, 240));
        }
    }

    /** @return string|bool true = solo cuerpo binario en GET */
    private function request(string $method, string $path, string $body, string $contentType, bool $returnBody = false): string|bool
    {
        $url = 'https://api.cloudflare.com/client/v4' . $path;
        $headers = [
            'Authorization: Bearer ' . $this->apiToken,
            'Content-Type: ' . $contentType,
        ];
        $ch = curl_init($url);
        if ($ch === false) {
            throw new RuntimeException('curl no disponible.');
        }
        curl_setopt_array($ch, [
            CURLOPT_CUSTOMREQUEST => $method,
            CURLOPT_HTTPHEADER => $headers,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 300,
            CURLOPT_POSTFIELDS => $method !== 'GET' && $body !== '' ? $body : null,
        ]);
        $response = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);
        if ($response === false) {
            throw new RuntimeException('R2 API: error de red');
        }
        if ($method === 'GET' && $returnBody && $code >= 200 && $code < 300) {
            return $response;
        }
        if ($code < 200 || $code >= 300) {
            throw new RuntimeException('R2 API HTTP ' . $code . ': ' . substr((string) $response, 0, 240));
        }
        if ($response !== '' && str_starts_with(trim($response), '{')) {
            $json = json_decode($response, true);
            if (is_array($json) && isset($json['success']) && $json['success'] !== true) {
                $msg = $json['errors'][0]['message'] ?? 'respuesta R2 no exitosa';
                throw new RuntimeException('R2 API: ' . $msg);
            }
        }
        return true;
    }
}