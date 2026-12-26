<?php
declare(strict_types=1);

namespace Trevix\Models;

/** RTMP Ingress reservado antes de pulsar «Iniciar LIVE» (modo OBS). */
final class LiveObsStaging extends Model
{
  /** @return array{host_user_id:int, room_name:string, obs_ingress_id:?string, obs_rtmp_url:?string, obs_stream_key:?string}|null */
    public static function forHost(int $hostId): ?array
    {
        return self::fetchOne(
            'SELECT host_user_id, room_name, obs_ingress_id, obs_rtmp_url, obs_stream_key
             FROM live_obs_staging WHERE host_user_id = ?',
            [$hostId]
        );
    }

    public static function upsert(
        int $hostId,
        string $roomName,
        string $ingressId,
        string $rtmpUrl,
        string $streamKey,
    ): void {
        self::execute(
            'INSERT INTO live_obs_staging (host_user_id, room_name, obs_ingress_id, obs_rtmp_url, obs_stream_key)
             VALUES (?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE room_name = VALUES(room_name), obs_ingress_id = VALUES(obs_ingress_id),
                 obs_rtmp_url = VALUES(obs_rtmp_url), obs_stream_key = VALUES(obs_stream_key), updated_at = NOW()',
            [$hostId, $roomName, $ingressId, $rtmpUrl, $streamKey]
        );
    }

    public static function clear(int $hostId): void
    {
        self::execute('DELETE FROM live_obs_staging WHERE host_user_id = ?', [$hostId]);
    }

    /** Vacía todo el staging OBS (tras liberar cuota Ingress en LiveKit). */
    public static function clearAll(): void
    {
        self::execute('DELETE FROM live_obs_staging');
    }

    /** @return list<string> */
    public static function allIngressIds(): array
    {
        $rows = self::fetchAll(
            "SELECT obs_ingress_id FROM live_obs_staging WHERE obs_ingress_id IS NOT NULL AND obs_ingress_id <> ''"
        );
        return self::ingressIdsFromRows($rows);
    }

    /** @param list<array<string, mixed>> $rows */
    private static function ingressIdsFromRows(array $rows): array
    {
        $out = [];
        foreach ($rows as $row) {
            $id = trim((string) ($row['obs_ingress_id'] ?? ''));
            if ($id !== '') {
                $out[$id] = true;
            }
        }
        return array_keys($out);
    }
}