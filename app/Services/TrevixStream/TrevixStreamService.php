<?php
declare(strict_types=1);

namespace Trevix\Services\TrevixStream;

use Trevix\Services\LiveKitService;

/**
 * Trevix Stream — API unificada: live cámara, chat de voz en vivo, OBS y llamadas.
 * Motor realtime delegado al núcleo WebRTC de TREVIX (salas JWT, sesiones en BD).
 */
final class TrevixStreamService
{
    /** @return array<string, mixed> */
    public static function hub(): array
    {
        return [
            'product'    => TrevixStreamSettings::PRODUCT,
            'version'    => TrevixStreamSettings::API_VERSION,
            'configured' => TrevixStreamSettings::enabled(),
            'client'     => TrevixStreamSettings::clientConfig(),
        ];
    }

    /** @param array<string, mixed> $payload */
    private static function wrap(array $payload): array
    {
        $payload['trevix_stream'] = [
            'product' => TrevixStreamSettings::PRODUCT,
            'version' => TrevixStreamSettings::API_VERSION,
        ];
        return $payload;
    }

    /** @return array<string, mixed> */
    public static function incoming(array $user): array
    {
        return self::wrap(['call' => LiveKitService::incoming($user)]);
    }

  /** @return array<string, mixed> */
    public static function startCall(array $caller, int $peerUserId, string $kind): array
    {
        return self::wrap(LiveKitService::startCall($caller, $peerUserId, $kind));
    }

  /** @return array<string, mixed> */
    public static function acceptCall(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::acceptCall($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function declineCall(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::declineCall($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function end(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::end($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function prepareObs(array $host): array
    {
        return self::wrap(LiveKitService::prepareObsLive($host));
    }

  /** @return array<string, mixed> */
    public static function overlayFeed(string $token, int $afterMsg, int $afterGift, string $kind): array
    {
        return LiveKitService::overlayFeed($token, $afterMsg, $afterGift, $kind);
    }

    /**
     * @param array{title?:?string, description?:?string, hashtags?:?string, category?:?string, cover_url?:?string, live_mode?:string, is_adult?:bool} $meta
     * @return array<string, mixed>
     */
    public static function startLive(array $host, array $meta): array
    {
        return self::wrap(LiveKitService::startLive($host, $meta));
    }

    /** @return array<string, mixed> */
    public static function listLives(array $viewer): array
    {
        return [
            'lives'          => LiveKitService::listLives($viewer),
            'trevix_stream'  => [
                'product' => TrevixStreamSettings::PRODUCT,
                'version' => TrevixStreamSettings::API_VERSION,
            ],
        ];
    }

  /** @return array<string, mixed> */
    public static function token(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::token($user, $sessionId));
    }

    /** @return array<string, mixed> */
    public static function show(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::show($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function like(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::like($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function messages(array $user, int $sessionId, int $afterId): array
    {
        return self::wrap(LiveKitService::messages($user, $sessionId, $afterId));
    }

  /** @return array<string, mixed> */
    public static function postMessage(array $user, int $sessionId, string $body, ?int $replyToId): array
    {
        return self::wrap(LiveKitService::postMessage($user, $sessionId, $body, $replyToId));
    }

    /** @return array<string, mixed> */
    public static function viewers(array $host, int $sessionId): array
    {
        return self::wrap(LiveKitService::listViewers($host, $sessionId));
    }

    /** @return array<string, mixed> */
    public static function speakers(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::stageRoster($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function inviteSpeaker(array $host, int $sessionId, int $userId): array
    {
        return self::wrap(LiveKitService::inviteSpeaker($host, $sessionId, $userId));
    }

  /** @return array<string, mixed> */
    public static function acceptSpeaker(array $user, int $sessionId): array
    {
        return self::wrap(LiveKitService::acceptSpeaker($user, $sessionId));
    }

  /** @return array<string, mixed> */
    public static function removeSpeaker(array $host, int $sessionId, int $userId): array
    {
        return self::wrap(LiveKitService::removeSpeaker($host, $sessionId, $userId));
    }
}