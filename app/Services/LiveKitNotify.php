<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Models\Community;
use Trevix\Models\Follow;
use Trevix\Models\Notification;
use Trevix\Models\PushDevice;
use Trevix\Models\User;

/** Avisos Firebase para llamadas LiveKit y lives. */
final class LiveKitNotify
{
    public static function incomingCall(int $peerId, int $sessionId, string $kind, array $caller): void
    {
        if (!Fcm::configured() || $peerId < 1 || $sessionId < 1) {
            return;
        }
        $devices = PushDevice::forUsers([$peerId]);
        if ($devices === []) {
            return;
        }
        $name = (string) ($caller['display_name'] ?: $caller['username'] ?? 'Alguien');
        $username = (string) ($caller['username'] ?? '');
        $avatar = !empty($caller['avatar_path']) ? absolute_url((string) $caller['avatar_path']) : '';
        $link = 'livekit-call.php?id=' . $sessionId;
        $body = $kind === 'video' ? 'Videollamada entrante' : 'Llamada entrante';
        $messages = [];
        foreach ($devices as $i => $device) {
            $platform = strtolower((string) ($device['platform'] ?? ''));
            $data = [
                'type'             => 'livekit_call',
                'session_id'       => (string) $sessionId,
                'kind'             => $kind,
                'caller_name'      => $name,
                'caller_username'  => $username,
                'caller_avatar'    => $avatar,
                'trevix_link'      => $link,
            ];
            $msg = [
                'token' => (string) $device['fcm_token'],
                'data'  => $data,
            ];
            // Android: solo «data» para que onMessageReceived construya la UI a pantalla completa (sin notificación FCM).
            if ($platform !== 'android') {
                $msg['notification'] = [
                    'title' => $name,
                    'body'  => $body,
                ];
            }
            $msg['android'] = [
                'priority' => 'HIGH',
                'ttl'      => '120s',
            ];
            if ($platform !== 'android') {
                $msg['android']['notification'] = [
                    'channel_id' => 'trevix_llamadas_tono',
                    'sound'      => 'trevix_llamada',
                ];
            }
            $msg['apns'] = [
                'headers' => ['apns-priority' => '10', 'apns-push-type' => 'alert'],
                'payload' => [
                    'aps' => [
                        'alert' => [
                            'title' => $name,
                            'body'  => $body,
                        ],
                        'sound'             => 'default',
                        'content-available' => 1,
                    ],
                    'trevix_link'     => $link,
                    'type'            => 'livekit_call',
                    'session_id'      => (string) $sessionId,
                    'kind'            => $kind,
                    'caller_name'     => $name,
                    'caller_username' => $username,
                    'caller_avatar'   => $avatar,
                ],
            ];
            $messages['lk' . $i] = $msg;
        }
        PushNotifier::record(Fcm::sendMany($messages), []);
    }

    /** Cancela la notificación de llamada entrante en el dispositivo del receptor. */
    public static function callEnded(int $peerId, int $sessionId): void
    {
        if (!Fcm::configured() || $peerId < 1 || $sessionId < 1) {
            return;
        }
        $devices = PushDevice::forUsers([$peerId]);
        if ($devices === []) {
            return;
        }
        $messages = [];
        foreach ($devices as $i => $device) {
            if (strtolower((string) ($device['platform'] ?? '')) !== 'android') {
                continue;
            }
            $messages['lke' . $i] = [
                'token' => (string) $device['fcm_token'],
                'data'  => [
                    'type'       => 'livekit_call_end',
                    'session_id' => (string) $sessionId,
                ],
                'android' => [
                    'priority' => 'HIGH',
                    'ttl'      => '120s',
                ],
            ];
        }
        if ($messages !== []) {
            PushNotifier::record(Fcm::sendMany($messages), []);
        }
    }

    /** Avisa a seguidores (in-app + push FCM) de que alguien está en vivo. */
    public static function liveStarted(array $host, int $sessionId, ?string $title): void
    {
        $hostId = (int) ($host['id'] ?? 0);
        if ($hostId < 1 || $sessionId < 1) {
            return;
        }
        $followerIds = Follow::followerIds($hostId, 400);
        $memberIds = [];
        foreach (Community::activeCommunityIdsForUser($hostId) as $communityId) {
            $memberIds = array_merge($memberIds, Community::activeMemberIds($communityId, $hostId, 200));
        }
        $targetIds = array_values(array_unique(array_merge($followerIds, $memberIds)));
        if ($targetIds === []) {
            return;
        }

        // Bandeja in-app (sin PushNotifier por fila: el aviso push va como livekit_live abajo).
        foreach (array_slice($targetIds, 0, 500) as $uid) {
            try {
                Notification::insertLiveStarted($uid, $hostId, $sessionId);
            } catch (\Throwable) {
            }
        }

        if (!Fcm::configured()) {
            return;
        }
        $devices = PushDevice::forUsers($targetIds);
        if ($devices === []) {
            return;
        }
        $name = (string) ($host['display_name'] ?: $host['username'] ?? 'Alguien');
        $username = (string) ($host['username'] ?? '');
        $link = 'livekit-live.php?id=' . $sessionId . '&u=' . rawurlencode($username);
        $body = $title !== null && $title !== ''
            ? $title
            : 'Está en vivo ahora · Entra a mirar';
        $messages = [];
        foreach (array_slice($devices, 0, 400) as $i => $device) {
            $messages['ll' . $i] = [
                'token' => (string) $device['fcm_token'],
                'data'  => [
                    'type'        => 'livekit_live',
                    'session_id'  => (string) $sessionId,
                    'username'    => $username,
                    'title'       => $name . ' · EN VIVO',
                    'body'        => $body,
                    'trevix_link' => $link,
                ],
                'android' => ['priority' => 'HIGH', 'ttl' => '600s'],
                'apns'    => [
                    'headers' => ['apns-priority' => '10', 'apns-push-type' => 'alert'],
                    'payload' => [
                        'aps' => [
                            'alert' => ['title' => $name . ' · EN VIVO', 'body' => $body],
                            'sound' => 'default',
                        ],
                        'trevix_link' => $link,
                    ],
                ],
            ];
        }
        PushNotifier::record(Fcm::sendMany($messages), []);
    }
}
