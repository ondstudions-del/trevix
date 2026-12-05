<?php
declare(strict_types=1);

namespace Trevix\Services\TrevixStream;

use Trevix\Models\AppSetting;
use Trevix\Services\Agora\AgoraSettings;
use Trevix\Services\LiveKitSettings;

/** Config pública de Trevix Stream (producto; transporte WebRTC vía backend TREVIX). */
final class TrevixStreamSettings
{
    public const PRODUCT = 'Trevix Stream';
    public const API_VERSION = 1;

    public static function enabled(): bool
    {
        return LiveKitSettings::configured() || AgoraSettings::useAgoraForObs();
    }

    /** @return array<string, mixed>|null */
    public static function clientConfig(): ?array
    {
        if (!self::enabled()) {
            return null;
        }
        $lk = LiveKitSettings::clientConfig();
        $agora = AgoraSettings::clientConfig();
        if ($lk === null && $agora === null) {
            return null;
        }
        $lk ??= ['url' => '', 'audio_calls' => true, 'video_calls' => false, 'live' => true];
        return [
            'product'      => self::PRODUCT,
            'version'      => self::API_VERSION,
            'realtime_url' => (string) ($lk['url'] ?? ''),
            'modes'        => [
                'camera'     => !empty($lk['live']),
                'voice_chat' => !empty($lk['live']),
                'obs'        => !empty($lk['live']),
                'audio_call' => !empty($lk['audio_calls']),
                'video_call' => !empty($lk['video_calls']),
            ],
            'ingress'      => [
                'obs'      => AppSetting::flag('livekit_live_broadcast') || AgoraSettings::useAgoraForObs(),
                'provider' => AgoraSettings::obsProvider(),
            ],
            'agora'        => $agora,
        ];
    }
}