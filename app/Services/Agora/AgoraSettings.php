<?php
declare(strict_types=1);

namespace Trevix\Services\Agora;

use DomainException;
use Trevix\Core\Config;
use Trevix\Models\AppSetting;

/** Credenciales Agora (RTC + Media Gateway / OBS). */
final class AgoraSettings
{
    private const CIPHER = 'AES-256-CBC';

    public static function obsProvider(): string
    {
        $file = (array) Config::get('app.agora', []);
        if (isset($file['obs_ingest_provider'])) {
            $p = strtolower(trim((string) $file['obs_ingest_provider']));
            if ($p === 'agora') {
                return 'agora';
            }
        }
        $p = strtolower(trim(AppSetting::get('obs_ingest_provider')));
        return $p === 'agora' ? 'agora' : 'livekit';
    }

    public static function useAgoraForObs(): bool
    {
        return self::obsProvider() === 'agora' && self::configuredForObs();
    }

    public static function configuredForObs(): bool
    {
        $c = self::resolve();
        return $c['app_id'] !== ''
            && $c['app_certificate'] !== ''
            && $c['customer_id'] !== ''
            && $c['customer_secret'] !== '';
    }

    /** @return array{app_id: string, app_certificate: string, customer_id: string, customer_secret: string, region: string, source: string} */
    public static function resolve(): array
    {
        $panel = [
            'app_id'          => trim(AppSetting::get('agora_app_id')),
            'app_certificate' => self::decrypt(AppSetting::get('agora_app_certificate')),
            'customer_id'     => trim(AppSetting::get('agora_customer_id')),
            'customer_secret' => self::decrypt(AppSetting::get('agora_customer_secret')),
        ];
        if (!in_array('', $panel, true)) {
            return $panel + [
                'region' => self::normalizeRegion(AppSetting::get('agora_region')),
                'source' => 'panel',
            ];
        }

        $file = self::fileConfig();
        $appId = trim((string) ($file['app_id'] ?? ''));
        $cert = trim((string) ($file['app_certificate'] ?? ''));
        $custId = trim((string) ($file['customer_id'] ?? ''));
        $custSec = trim((string) ($file['customer_secret'] ?? ''));
        $region = strtolower(trim((string) ($file['region'] ?? 'na')));
        if ($appId !== '' && $cert !== '' && $custId !== '' && $custSec !== '') {
            return [
                'app_id'            => $appId,
                'app_certificate'   => $cert,
                'customer_id'       => $custId,
                'customer_secret'   => $custSec,
                'region'            => self::normalizeRegion($region),
                'source'            => 'file',
            ];
        }

        $appId = trim(AppSetting::get('agora_app_id'));
        $cert = self::decrypt(AppSetting::get('agora_app_certificate'));
        $custId = trim(AppSetting::get('agora_customer_id'));
        $custSec = self::decrypt(AppSetting::get('agora_customer_secret'));
        $region = self::normalizeRegion(AppSetting::get('agora_region'));
        $source = $appId !== '' || $cert !== '' ? 'panel' : 'none';

        return [
            'app_id'          => $appId,
            'app_certificate' => $cert,
            'customer_id'     => $custId,
            'customer_secret' => $custSec,
            'region'          => $region,
            'source'          => $source,
        ];
    }

    /** Config pública para la app (sin secretos). */
    public static function clientConfig(): ?array
    {
        if (!self::configuredForObs()) {
            return null;
        }
        $c = self::resolve();
        return [
            'app_id'   => $c['app_id'],
            'region'   => $c['region'],
            'obs'      => self::useAgoraForObs(),
        ];
    }

    public static function rtmpServer(): string
    {
        $region = self::resolve()['region'];
        return 'rtmp://rtls-ingress-prod-' . $region . '.agoramdn.com/live';
    }

    /**
     * @param array{obs_ingest_provider?: string, agora_region?: string} $flags
     * @return array{app_id: string, obs_provider: string}
     */
    public static function saveFromPanel(
        string $appId,
        string $appCertificate,
        string $customerId,
        string $customerSecret,
        string $region,
        string $obsProvider,
        array $flags = [],
    ): array {
        $appId = trim($appId);
        $customerId = trim($customerId);
        $region = self::normalizeRegion($region);
        $obsProvider = strtolower(trim($obsProvider)) === 'agora' ? 'agora' : 'livekit';

        if ($appId === '' || strlen($appId) < 10) {
            throw new DomainException('Indica el App ID de Agora.');
        }
        if ($customerId === '' || strlen($customerId) < 4) {
            throw new DomainException('Indica el Customer ID de Agora (REST).');
        }

        $currentCert = self::decrypt(AppSetting::get('agora_app_certificate'));
        $newCert = trim($appCertificate) !== '' ? trim($appCertificate) : $currentCert;
        $currentSec = self::decrypt(AppSetting::get('agora_customer_secret'));
        $newSec = trim($customerSecret) !== '' ? trim($customerSecret) : $currentSec;
        if ($newCert === '' || strlen($newCert) < 16) {
            throw new DomainException('Escribe el App Certificate de Agora.');
        }
        if ($newSec === '' || strlen($newSec) < 8) {
            throw new DomainException('Escribe el Customer Secret de Agora (REST).');
        }

        AppSetting::set('agora_app_id', $appId);
        AppSetting::set('agora_app_certificate', self::encrypt($newCert));
        AppSetting::set('agora_customer_id', $customerId);
        AppSetting::set('agora_customer_secret', self::encrypt($newSec));
        AppSetting::set('agora_region', $region);
        AppSetting::set('obs_ingest_provider', $obsProvider);

        return ['app_id' => $appId, 'obs_provider' => $obsProvider];
    }

    /** @return array<string, string> */
    private static function fileConfig(): array
    {
        $path = defined('BASE_PATH') ? BASE_PATH . '/config/agora.credentials.php' : '';
        if ($path !== '' && is_file($path)) {
            $data = require $path;
            return is_array($data) ? $data : [];
        }
        return (array) Config::get('app.agora', []);
    }

    private static function normalizeRegion(string $region): string
    {
        $region = strtolower(trim($region));
        return in_array($region, ['na', 'eu', 'ap', 'cn'], true) ? $region : 'na';
    }

    private static function cryptoKey(): string
    {
        $parts = [
            (string) Config::get('database.password', ''),
            (string) Config::get('app.url', ''),
            (string) Config::get('app.name', 'TREVIX'),
            'agora-v1',
        ];
        return hash('sha256', implode('|', $parts), true);
    }

    private static function encrypt(string $plain): string
    {
        $iv = random_bytes(16);
        $cipher = openssl_encrypt($plain, self::CIPHER, self::cryptoKey(), OPENSSL_RAW_DATA, $iv);
        if ($cipher === false) {
            return '';
        }
        return base64_encode($iv . $cipher);
    }

    private static function decrypt(string $stored): string
    {
        if ($stored === '') {
            return '';
        }
        $raw = base64_decode($stored, true);
        if ($raw === false || strlen($raw) < 17) {
            return '';
        }
        $iv = substr($raw, 0, 16);
        $cipher = substr($raw, 16);
        $plain = openssl_decrypt($cipher, self::CIPHER, self::cryptoKey(), OPENSSL_RAW_DATA, $iv);
        return is_string($plain) ? $plain : '';
    }
}