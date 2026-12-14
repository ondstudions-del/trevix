<?php
declare(strict_types=1);

namespace Trevix\Services\Agora;

use Trevix\Core\ActionError;
use Trevix\Models\LiveObsStaging;
use Trevix\Models\User;
use Trevix\Services\LiveKitService;

/** OBS vía Agora Media Gateway (sin LiveKit Ingress). */
final class AgoraObsService
{
    public static function obsRoomForHost(int $hostId): string
    {
        return 'trevix-live-obs-' . $hostId;
    }

    public static function publisherUid(int $hostId): int
    {
        return $hostId > 0 ? $hostId : 1;
    }

    /** @return array<string, mixed> */
    public static function prepare(array $host): array
    {
        if (!User::isStreamer($host)) {
            throw new ActionError('Solo las cuentas Stream pueden emitir en vivo.', 403);
        }
        $uid = (int) $host['id'];
        $staging = LiveObsStaging::forHost($uid);
        if ($staging !== null && trim((string) ($staging['obs_rtmp_url'] ?? '')) !== '' && trim((string) ($staging['obs_stream_key'] ?? '')) !== '') {
            return LiveKitService::obsBundlePublic($staging, null);
        }
        $room = ($staging !== null && trim((string) ($staging['room_name'] ?? '')) !== '')
            ? (string) $staging['room_name']
            : self::obsRoomForHost($uid);
        try {
            $ing = AgoraObsGateway::createStreamingKey($room, self::publisherUid($uid));
        } catch (ActionError $e) {
            throw $e;
        } catch (\Throwable) {
            throw new ActionError(
                'No se pudo preparar RTMP para OBS (Agora). Revisa App ID, certificado y Media Gateway.',
                502,
            );
        }
        LiveObsStaging::upsert($uid, $room, $ing['ingress_id'], $ing['rtmp_url'], $ing['stream_key']);
        $bundle = LiveKitService::obsBundlePublic([
            'obs_rtmp_url'   => $ing['rtmp_url'],
            'obs_stream_key' => $ing['stream_key'],
        ], null);
        if ($bundle === null) {
            throw new ActionError(
                'No se pudo preparar RTMP para OBS (Agora). Revisa App ID, certificado y Media Gateway.',
                502,
            );
        }
        return $bundle;
    }

    /** @return array{app_id: string, channel: string, uid: int, token: string}|null */
    public static function playbackForUser(array $user, string $channel, int $publisherUid, bool $asPublisher): ?array
    {
        if (!AgoraSettings::configuredForObs()) {
            return null;
        }
        $c = AgoraSettings::resolve();
        require_once __DIR__ . '/DynamicKey/AccessToken.php';
        require_once __DIR__ . '/DynamicKey/RtcTokenBuilder.php';
        $viewerUid = max(1, (int) $user['id']);
        if (!$asPublisher && $viewerUid === $publisherUid) {
            // El host OBS publica con su user id vía RTMP; la vista previa no puede reutilizar ese uid.
            $viewerUid = 2_000_000_000 + ($viewerUid % 1_000_000_000);
            if ($viewerUid > 4_294_967_295) {
                $viewerUid = ($viewerUid % 4_294_967_295) + 1;
            }
        }
        $role = $asPublisher
            ? \RtcTokenBuilder::RolePublisher
            : \RtcTokenBuilder::RoleSubscriber;
        $expire = time() + 6 * 3600;
        $token = \RtcTokenBuilder::buildTokenWithUid(
            $c['app_id'],
            $c['app_certificate'],
            $channel,
            $viewerUid,
            $role,
            $expire,
        );
        return [
            'provider' => 'agora',
            'app_id'   => $c['app_id'],
            'channel'  => $channel,
            'uid'      => $viewerUid,
            'token'    => $token,
            'host_uid' => $publisherUid,
        ];
    }

    public static function revokeIngress(?string $ingressId, ?string $streamKey): void
    {
        $key = trim((string) $streamKey);
        if ($key === '' && $ingressId !== null && $ingressId !== '') {
            $key = str_starts_with($ingressId, 'agora:') ? substr($ingressId, 6) : $ingressId;
        }
        if ($key !== '') {
            AgoraObsGateway::deleteStreamingKey($key);
        }
    }
}