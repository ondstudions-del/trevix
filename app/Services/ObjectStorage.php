<?php
declare(strict_types=1);

namespace Trevix\Services;

use Throwable;
use Trevix\Core\Config;

/**
 * Almacenamiento de multimedia pública (uploads/*) en Cloudflare R2.
 * storage/* sigue en disco del servidor (chat protegido, comprobantes, etc.).
 */
final class ObjectStorage
{
    private static R2Client|R2ApiClient|null $client = null;

    public static function usesR2(): bool
    {
        if (Config::get('app.storage.driver') !== 'r2') {
            return false;
        }
        $r2 = (array) Config::get('app.storage.r2', []);
        if (($r2['bucket'] ?? '') === '') {
            return false;
        }
        if (($r2['access_key_id'] ?? '') !== '' && ($r2['secret_access_key'] ?? '') !== '') {
            return true;
        }
        return (string) ($r2['api_token'] ?? '') !== '';
    }

    public static function cdnUrl(): string
    {
        $cdn = (string) Config::get('app.storage.cdn_url', '');
        if ($cdn !== '') {
            return rtrim($cdn, '/');
        }
        return rtrim((string) Config::get('app.storage.r2.public_base_url', ''), '/');
    }

    public static function isPublicUploadPath(string $relative): bool
    {
        $path = ltrim(str_replace('\\', '/', $relative), '/');
        return str_starts_with($path, 'uploads/');
    }

    /**
     * URL pública de un upload: CDN si el archivo ya no está en el servidor; si sigue en disco, '' (usa treviix.app).
     */
    public static function publicCdnOrEmpty(string $pathOnly): string
    {
        $pathOnly = ltrim(str_replace('\\', '/', $pathOnly), '/');
        if ($pathOnly === '' || !self::isPublicUploadPath($pathOnly)) {
            return '';
        }
        $cdn = self::cdnUrl();
        if ($cdn === '') {
            return '';
        }
        $local = BASE_PATH . '/' . $pathOnly;
        if (is_file($local)) {
            return '';
        }
        return $cdn . '/' . $pathOnly;
    }

    /** Tras guardar en disco, sube a R2 si está configurado. */
    public static function mirror(string $relativePath, ?string $mime = null): void
    {
        try {
            self::mirrorStrict($relativePath, $mime);
        } catch (Throwable $e) {
            error_log('[ObjectStorage] mirror ' . $relativePath . ': ' . $e->getMessage());
            if ((bool) Config::get('app.storage.strict', false)) {
                throw $e;
            }
        }
    }

    /** Igual que mirror pero propaga errores de subida (migraciones / scripts). */
    public static function mirrorStrict(string $relativePath, ?string $mime = null): void
    {
        if (!self::usesR2() || !self::isPublicUploadPath($relativePath)) {
            return;
        }
        $local = BASE_PATH . '/' . ltrim($relativePath, '/');
        if (!is_file($local)) {
            return;
        }
        $mime ??= self::guessMime($local);
        self::client()->putFile(ltrim($relativePath, '/'), $local, $mime);
        if ((bool) Config::get('app.storage.remove_local_after_sync', false)) {
            @unlink($local);
        }
    }

    public static function purge(string $relativePath): void
    {
        if (!self::usesR2() || !self::isPublicUploadPath($relativePath)) {
            return;
        }
        try {
            self::client()->deleteObject(ltrim($relativePath, '/'));
        } catch (Throwable $e) {
            error_log('[ObjectStorage] purge ' . $relativePath . ': ' . $e->getMessage());
        }
    }

    public static function copy(string $from, string $to): void
    {
        if (!self::usesR2() || !self::isPublicUploadPath($from) || !self::isPublicUploadPath($to)) {
            return;
        }
        try {
            self::client()->copyObject(ltrim($from, '/'), ltrim($to, '/'));
        } catch (Throwable $e) {
            error_log('[ObjectStorage] copy: ' . $e->getMessage());
            self::mirror($to);
        }
    }

    private static function client(): R2Client|R2ApiClient
    {
        if (self::$client instanceof R2Client || self::$client instanceof R2ApiClient) {
            return self::$client;
        }
        $r2 = (array) Config::get('app.storage.r2', []);
        $accountId = (string) ($r2['account_id'] ?? '');
        $bucket = (string) $r2['bucket'];
        if (($r2['access_key_id'] ?? '') !== '' && ($r2['secret_access_key'] ?? '') !== '') {
            self::$client = new R2Client(
                (string) $r2['access_key_id'],
                (string) $r2['secret_access_key'],
                $accountId,
                $bucket,
            );
            return self::$client;
        }
        if ((string) ($r2['api_token'] ?? '') !== '') {
            self::$client = new R2ApiClient((string) $r2['api_token'], $accountId, $bucket);
            return self::$client;
        }
        throw new \RuntimeException('R2 sin credenciales (S3 o api_token).');
    }

    private static function guessMime(string $localPath): string
    {
        $mime = (new \finfo(FILEINFO_MIME_TYPE))->file($localPath);
        return is_string($mime) && $mime !== '' ? $mime : 'application/octet-stream';
    }
}