<?php
declare(strict_types=1);

namespace Trevix\Services\Agora;

use RuntimeException;
use Trevix\Core\ActionError;

/** Media Gateway: claves RTMP para OBS → canal Agora. */
final class AgoraObsGateway
{
    private const TIMEOUT = 15;

    /**
     * @return array{ingress_id: string, rtmp_url: string, stream_key: string, channel: string, publisher_uid: int}
     */
    public static function createStreamingKey(string $channel, int $publisherUid): array
    {
        $c = AgoraSettings::resolve();
        $channel = substr(trim($channel), 0, 63);
        $publisherUid = max(1, min(4294967295, $publisherUid));
        $body = [
            'settings' => [
                'channel'     => $channel,
                'uid'         => (string) $publisherUid,
                'expiresAfter' => 0,
            ],
        ];
        $data = self::restPost(
            '/' . $c['region'] . '/v1/projects/' . $c['app_id'] . '/rtls/ingress/streamkeys',
            $body,
        );
        $streamKey = trim((string) ($data['data']['streamKey'] ?? $data['streamKey'] ?? ''));
        if ($streamKey === '') {
            throw new RuntimeException('Agora no devolvió stream key para OBS.');
        }
        $ingressId = substr($streamKey, 0, 120);

        return [
            'ingress_id'    => 'agora:' . $ingressId,
            'rtmp_url'      => AgoraSettings::rtmpServer(),
            'stream_key'    => $streamKey,
            'channel'       => $channel,
            'publisher_uid' => $publisherUid,
        ];
    }

    public static function deleteStreamingKey(string $streamKey): void
    {
        $streamKey = trim($streamKey);
        if ($streamKey === '') {
            return;
        }
        if (str_starts_with($streamKey, 'agora:')) {
            $streamKey = substr($streamKey, 6);
        }
        $c = AgoraSettings::resolve();
        try {
            self::restDelete(
                '/' . $c['region'] . '/v1/projects/' . $c['app_id'] . '/rtls/ingress/streamkeys/' . rawurlencode($streamKey),
            );
        } catch (\Throwable) {
        }
    }

    /** @param array<string, mixed> $body */
    private static function restPost(string $path, array $body): array
    {
        $c = AgoraSettings::resolve();
        $json = json_encode($body, JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
        $auth = base64_encode($c['customer_id'] . ':' . $c['customer_secret']);
        $headers = [
            'Content-Type: application/json',
            'Authorization: Basic ' . $auth,
            'Accept: application/json',
        ];
        $lastMsg = '';
        $lastStatus = 0;
        foreach (['https://api.agora.io', 'https://api.sd-rtn.com'] as $host) {
            $ch = curl_init($host . $path);
            if ($ch === false) {
                continue;
            }
            curl_setopt_array($ch, [
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_POST           => true,
                CURLOPT_POSTFIELDS     => $json,
                CURLOPT_HTTPHEADER     => $headers,
                CURLOPT_TIMEOUT        => self::TIMEOUT,
            ]);
            $raw = curl_exec($ch);
            $lastStatus = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
            curl_close($ch);
            $data = is_string($raw) ? json_decode($raw, true) : null;
            if ($lastStatus >= 200 && $lastStatus < 300) {
                return is_array($data) ? $data : [];
            }
            $lastMsg = is_array($data) ? (string) ($data['message'] ?? $data['reason'] ?? '') : '';
        }
        $msg = $lastMsg !== '' ? $lastMsg : 'Agora Media Gateway rechazó la solicitud (' . $lastStatus . ').';
        if ($lastStatus === 401 || $lastStatus === 403) {
            // Nunca devolver 401/403 de Agora a la app: el cliente lo interpreta como «sesión cerrada»
            // y saca al usuario al login (aunque su token de TREVIX siga siendo válido).
            $msg = 'Agora rechazó las credenciales REST (Customer ID / Secret) o Media Gateway no está autorizado. Revisa el panel › LiveKit › Agora OBS y console.agora.io → Media Gateway.';
            throw new ActionError($msg, 502);
        }
        if (stripos($msg, 'vendor/appid') !== false || stripos($msg, 'vendor key') !== false) {
            $msg = 'Media Gateway aún no está activo para este App ID en Agora. En console.agora.io → proyecto Trevix → Media Gateway (debe estar ON) o RTC Services → Media Gateway; espera 2–5 min y Reintentar.';
        } elseif (stripos($msg, 'gateway') !== false && stripos($msg, 'enable') !== false) {
            $msg = 'Activa Media Gateway en la consola de Agora para este proyecto.';
        }
        // Solo reenviar códigos de servicio/límite; el resto se unifica en 502 para no confundir con auth de TREVIX.
        $status = in_array($lastStatus, [429, 503, 504], true) ? $lastStatus : 502;
        throw new ActionError($msg, $status);
    }

    private static function restDelete(string $path): void
    {
        $c = AgoraSettings::resolve();
        $url = 'https://api.agora.io' . $path;
        $auth = base64_encode($c['customer_id'] . ':' . $c['customer_secret']);
        $ch = curl_init($url);
        if ($ch === false) {
            return;
        }
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CUSTOMREQUEST  => 'DELETE',
            CURLOPT_HTTPHEADER     => [
                'Authorization: Basic ' . $auth,
                'Accept: application/json',
            ],
            CURLOPT_TIMEOUT        => self::TIMEOUT,
        ]);
        curl_exec($ch);
        curl_close($ch);
    }
}