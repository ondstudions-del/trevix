<?php
declare(strict_types=1);

namespace Trevix\Services;

use RuntimeException;
use Trevix\Core\ActionError;

/**
 * RTMP Ingress de LiveKit (OBS → sala). Requiere Ingress activado en LiveKit Cloud o en el servidor propio.
 *
 * @see https://docs.livekit.io/home/ingress/overview/
 */
final class LiveKitIngress
{
    private const TIMEOUT = 8;

    /**
     * Generación del Ingress: 720p30 HIGH_MOTION (~2,5 Mbps, 3 capas simulcast).
     * Si cambia el prefijo, ensureRtmpForRoom recrea el punto RTMP (la clave OBS se renueva).
     */
    private const INGRESS_NAME_PREFIX = 'trevix-hm720-';

    /** Perfil LiveKit: más bitrate para movimiento fluido sin saltar a 1080p. */
    private const VIDEO_PRESET = 'H264_720P_30FPS_3_LAYERS_HIGH_MOTION';

    private const AUDIO_PRESET = 'OPUS_STEREO_96KBPS';

    /** @return array{ingress_id: string, rtmp_url: string, stream_key: string} */
    public static function createRtmp(string $roomName): array
    {
        $creds = LiveKitSettings::resolve();
        $token = LiveKitToken::create(
            $creds['api_key'],
            $creds['api_secret'],
            'trevix-ingress-' . bin2hex(random_bytes(4)),
            'TREVIX',
            ['ingressAdmin' => true],
            300,
        );
        $body = [
            'inputType'           => 'RTMP_INPUT',
            'name'                => self::INGRESS_NAME_PREFIX . substr($roomName, 0, 40),
            'roomName'            => $roomName,
            'participantIdentity' => 'trevix_obs',
            'participantName'     => 'OBS',
            // RTMP requiere transcodificación en LiveKit (solo WHIP puede omitirla).
            'enableTranscoding'   => true,
            'video'               => [
                'source' => 'CAMERA',
                'preset' => self::VIDEO_PRESET,
            ],
            'audio'               => [
                'source' => 'MICROPHONE',
                'preset' => self::AUDIO_PRESET,
            ],
        ];
        $data = self::postTwirp($creds, 'livekit.Ingress/CreateIngress', $token, $body);
        $ingressId = (string) ($data['ingressId'] ?? $data['ingress_id'] ?? '');
        $url = trim((string) ($data['url'] ?? ''));
        $key = trim((string) ($data['streamKey'] ?? $data['stream_key'] ?? ''));
        if ($ingressId === '' || $url === '' || $key === '') {
            throw new RuntimeException('LiveKit no devolvió la URL RTMP para OBS.');
        }
        [$server, $streamKey] = self::splitObsCredentials($url, $key);
        return [
            'ingress_id'  => $ingressId,
            'rtmp_url'    => $server,
            'stream_key'  => $streamKey,
        ];
    }

    /**
     * RTMP para una sala fija: reutiliza el ingress existente en LiveKit (no crea otro).
     *
     * @return array{ingress_id: string, rtmp_url: string, stream_key: string}
     */
    public static function ensureRtmpForRoom(string $roomName): array
    {
        $roomName = trim($roomName);
        if ($roomName === '') {
            throw new RuntimeException('Sala RTMP inválida.');
        }
        if (self::roomHasCurrentIngress($roomName)) {
            $existing = self::findRtmpForRoom($roomName);
            if ($existing !== null) {
                return $existing;
            }
        }
        // Prefijo antiguo (p. ej. trevix- sin hm720) o sin Ingress: recrear con el perfil actual.
        self::deleteForRoom($roomName);
        self::reclaimIngressCapacity();
        try {
            return self::createRtmp($roomName);
        } catch (ActionError $e) {
            if (!self::isIngressQuotaMessage($e->getMessage())) {
                throw $e;
            }
            // Plan Build: máx. 2 Ingress; vaciar slots y un solo CreateIngress (sin bucles de purga).
            self::purgeAllIngressInCloud();
            try {
                \Trevix\Models\LiveObsStaging::clearAll();
            } catch (\Throwable) {
            }
            return self::createRtmp($roomName);
        }
    }

    /** True si la sala ya tiene un Ingress de la generación actual (perfil HIGH_MOTION). */
    private static function roomHasCurrentIngress(string $roomName): bool
    {
        foreach (self::listIngress($roomName) as $row) {
            $name = (string) ($row['name'] ?? '');
            if (str_starts_with($name, self::INGRESS_NAME_PREFIX)) {
                return true;
            }
        }
        return false;
    }

    /**
     * Quita ingress TREVIX conocidos en BD y huérfanos en LiveKit Cloud antes de crear otro RTMP.
     * @param bool $nuclear si true, borra TODOS los Ingress del proyecto (libera los 2 slots del plan Build).
     */
    public static function reclaimIngressCapacity(bool $nuclear = false): void
    {
        self::purgeKnownIngressIds();
        self::purgeTrevixIngressInCloud();
        if ($nuclear) {
            self::purgeAllIngressInCloud();
            // Claves OBS en staging apuntan a Ingress ya borrados.
            try {
                \Trevix\Models\LiveObsStaging::clearAll();
            } catch (\Throwable) {
            }
        }
    }

    /** Elimina todos los ingress de una sala (p. ej. staging OBS por host). */
    public static function deleteForRoom(string $roomName): void
    {
        $roomName = trim($roomName);
        if ($roomName === '') {
            return;
        }
        foreach (self::listIngress($roomName) as $row) {
            $id = (string) ($row['ingressId'] ?? $row['ingress_id'] ?? '');
            if ($id !== '') {
                self::delete($id);
            }
        }
    }

    public static function purgeKnownIngressIds(): void
    {
        $ids = array_merge(
            \Trevix\Models\LiveObsStaging::allIngressIds(),
            \Trevix\Models\LiveSession::allObsIngressIds(),
        );
        foreach (array_unique($ids) as $id) {
            self::delete($id);
        }
    }

    public static function purgeAllTrevixIngress(): void
    {
        self::reclaimIngressCapacity();
    }

    /** Lista todos los ingress del proyecto y borra los de TREVIX (libera cuota de objetos Ingress). */
    public static function purgeTrevixIngressInCloud(): void
    {
        foreach (self::listIngress(null) as $row) {
            if (!self::isTrevixIngressRow($row)) {
                continue;
            }
            $id = trim((string) ($row['ingressId'] ?? $row['ingress_id'] ?? ''));
            if ($id !== '') {
                self::delete($id);
            }
        }
    }

    /** Borra todos los Ingress del proyecto LiveKit (necesario cuando la cuota es 2 y hay basura no-TREVIX). */
    public static function purgeAllIngressInCloud(): void
    {
        foreach (self::listIngress(null) as $row) {
            $id = trim((string) ($row['ingressId'] ?? $row['ingress_id'] ?? ''));
            if ($id !== '') {
                self::delete($id);
            }
        }
    }

    /** @param array<string, mixed> $row */
    private static function isTrevixIngressRow(array $row): bool
    {
        $name = strtolower((string) ($row['name'] ?? ''));
        if (str_starts_with($name, 'trevix-')) {
            return true;
        }
        $room = strtolower((string) ($row['roomName'] ?? $row['room_name'] ?? ''));
        if (str_starts_with($room, 'trevix-live-obs-') || str_starts_with($room, 'trevix-live-')) {
            return true;
        }
        $identity = strtolower((string) ($row['participantIdentity'] ?? $row['participant_identity'] ?? ''));
        return $identity === 'trevix_obs';
    }

    /** @return array{ingress_id: string, rtmp_url: string, stream_key: string}|null */
    public static function findRtmpForRoomPublic(string $roomName): ?array
    {
        return self::findRtmpForRoom(trim($roomName));
    }

    /** @return array{ingress_id: string, rtmp_url: string, stream_key: string}|null */
    private static function findRtmpForRoom(string $roomName): ?array
    {
        foreach (self::listIngress($roomName) as $row) {
            $parsed = self::rowToCredentials($row);
            if ($parsed !== null) {
                return $parsed;
            }
        }
        return null;
    }

    /** @param array<string, mixed> $row */
    private static function rowToCredentials(array $row): ?array
    {
        $ingressId = trim((string) ($row['ingressId'] ?? $row['ingress_id'] ?? ''));
        $url = trim((string) ($row['url'] ?? ''));
        $key = trim((string) ($row['streamKey'] ?? $row['stream_key'] ?? ''));
        if ($ingressId === '' || $url === '') {
            return null;
        }
        [$server, $streamKey] = self::splitObsCredentials($url, $key);
        if ($streamKey === '') {
            return null;
        }
        return [
            'ingress_id' => $ingressId,
            'rtmp_url'   => $server,
            'stream_key' => $streamKey,
        ];
    }

    private static function isIngressQuotaMessage(string $msg): bool
    {
        $msg = strtolower($msg);
        return str_contains($msg, 'ingress minutes')
            || str_contains($msg, 'ingress_minutes')
            || str_contains($msg, 'límite de ingress')
            || str_contains($msg, 'limite de ingress')
            || str_contains($msg, 'cuota de ingress')
            || str_contains($msg, 'ingress agotad')
            || str_contains($msg, 'ingress object')
            || str_contains($msg, 'total ingress')
            || str_contains($msg, 'object limit')
            || str_contains($msg, 'limit exceeded')
            || str_contains($msg, 'quota');
    }

    /** @return list<array<string, mixed>> */
    private static function listIngress(?string $roomName = null): array
    {
        $creds = LiveKitSettings::resolve();
        $token = LiveKitToken::create(
            $creds['api_key'],
            $creds['api_secret'],
            'trevix-ingress-list',
            'TREVIX',
            ['ingressAdmin' => true],
            120,
        );
        // Twirp espera objeto JSON; «[]» provoca «the json request could not be decoded» en LiveKit.
        $body = $roomName !== null && $roomName !== ''
            ? ['roomName' => $roomName]
            : new \stdClass();
        $data = self::postTwirp($creds, 'livekit.Ingress/ListIngress', $token, $body);
        $items = $data['items'] ?? [];
        return is_array($items) ? $items : [];
    }

    public static function delete(string $ingressId): void
    {
        $ingressId = trim($ingressId);
        if ($ingressId === '') {
            return;
        }
        $creds = LiveKitSettings::resolve();
        $token = LiveKitToken::create(
            $creds['api_key'],
            $creds['api_secret'],
            'trevix-ingress-del',
            'TREVIX',
            ['ingressAdmin' => true],
            120,
        );
        try {
            self::postTwirp($creds, 'livekit.Ingress/DeleteIngress', $token, ['ingressId' => $ingressId]);
        } catch (\Throwable) {
        }
    }

    /**
     * OBS usa «Servidor» + «Clave de retransmisión». LiveKit a veces devuelve la clave en la URL.
     *
     * @return array{0: string, 1: string}
     */
    private static function splitObsCredentials(string $url, string $streamKey): array
    {
        if ($streamKey !== '') {
            return [rtrim($url, '/'), $streamKey];
        }
        $path = parse_url($url, PHP_URL_PATH);
        $base = $url;
        if (is_string($path) && $path !== '' && $path !== '/') {
            $pos = strrpos($url, $path);
            if ($pos !== false) {
                $base = rtrim(substr($url, 0, $pos) . rtrim(dirname($path), '/'), '/');
                $key = ltrim(substr($path, strrpos($path, '/') ?: 0), '/');
                if ($key !== '') {
                    return [$base, $key];
                }
            }
        }
        return [rtrim($url, '/'), $streamKey];
    }

    /** @param array<string, mixed>|\stdClass $body */
    private static function postTwirp(array $creds, string $path, string $bearer, array|\stdClass $body): array
    {
        $api = self::apiBase((string) $creds['url']);
        $url = $api . '/twirp/' . $path;
        $json = json_encode($body, JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
        $ch = curl_init($url);
        if ($ch === false) {
            throw new RuntimeException('No se pudo conectar con LiveKit.');
        }
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_POST           => true,
            CURLOPT_POSTFIELDS     => $json,
            CURLOPT_HTTPHEADER     => [
                'Content-Type: application/json',
                'Authorization: Bearer ' . $bearer,
                'Accept: application/json',
            ],
            CURLOPT_TIMEOUT        => self::TIMEOUT,
            CURLOPT_SSL_VERIFYPEER => true,
            CURLOPT_SSL_VERIFYHOST => 2,
        ]);
        $raw = curl_exec($ch);
        $status = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        $err = curl_error($ch);
        curl_close($ch);
        if ($raw === false) {
            throw new RuntimeException('LiveKit Ingress: ' . ($err !== '' ? $err : 'sin respuesta'));
        }
        $data = json_decode($raw, true);
        if ($status < 200 || $status >= 300) {
            $msg = is_array($data) ? (string) ($data['msg'] ?? $data['message'] ?? '') : '';
            if ($msg !== '' && self::isIngressQuotaMessage($msg)) {
                $msg = 'Límite de Ingress en LiveKit. Espera unos minutos o cierra otras emisiones RTMP antes de crear una nueva.';
            }
            throw new ActionError(
                $msg !== '' ? $msg : 'No se pudo crear el punto RTMP para OBS. Comprueba que Ingress está activado en LiveKit.',
                $status >= 400 && $status < 600 ? $status : 502,
            );
        }
        return is_array($data) ? $data : [];
    }

    private static function apiBase(string $wssUrl): string
    {
        return rtrim(preg_replace('#^wss#i', 'https', trim($wssUrl)), '/');
    }
}