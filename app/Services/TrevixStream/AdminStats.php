<?php
declare(strict_types=1);

namespace Trevix\Services\TrevixStream;

use Trevix\Services\TrevixStream\TrevixStreamSettings;

/** Estadísticas Trevix Stream para el panel admin (tabla live_sessions). */
final class AdminStats
{
    /** @return array<string, mixed> */
    public static function dashboard(): array
    {
        $db = \Trevix\Core\Database::connection();
        $activeLives = (int) $db->query(
            "SELECT COUNT(*) FROM live_sessions WHERE kind = 'live' AND status = 'active'"
        )->fetchColumn();
        $activeCalls = (int) $db->query(
            "SELECT COUNT(*) FROM live_sessions WHERE kind IN ('audio','video') AND status IN ('active','ringing')"
        )->fetchColumn();
        $today = (int) $db->query(
            "SELECT COUNT(*) FROM live_sessions WHERE DATE(COALESCE(started_at, created_at)) = CURDATE()"
        )->fetchColumn();
        $week = (int) $db->query(
            "SELECT COUNT(*) FROM live_sessions WHERE COALESCE(started_at, created_at) >= DATE_SUB(NOW(), INTERVAL 7 DAY)"
        )->fetchColumn();
        $byMode = [];
        foreach ($db->query(
            "SELECT live_mode, COUNT(*) AS c FROM live_sessions WHERE kind = 'live' GROUP BY live_mode"
        )->fetchAll(\PDO::FETCH_ASSOC) as $row) {
            $byMode[(string) $row['live_mode']] = (int) $row['c'];
        }
        $totals = $db->query(
            "SELECT
                COALESCE(SUM(likes_count), 0) AS likes,
                COALESCE(SUM(viewers_peak), 0) AS viewers_peak,
                COALESCE(SUM(unique_viewers), 0) AS unique_viewers,
                COALESCE(SUM(gifts_total_cents), 0) AS gifts_cents,
                COALESCE(SUM(join_count), 0) AS joins
             FROM live_sessions WHERE kind = 'live'"
        )->fetch(\PDO::FETCH_ASSOC);
        $recent = [];
        foreach ($db->query(
            "SELECT s.id, s.kind, s.live_mode, s.status, s.title, s.viewers_peak, s.likes_count,
                    s.started_at, s.ended_at, u.username AS host_username
             FROM live_sessions s
             INNER JOIN users u ON u.id = s.host_user_id
             ORDER BY s.id DESC LIMIT 25"
        )->fetchAll(\PDO::FETCH_ASSOC) as $row) {
            $recent[] = [
                'id'             => (int) $row['id'],
                'kind'           => (string) $row['kind'],
                'live_mode'      => (string) ($row['live_mode'] ?? 'camera'),
                'status'         => (string) $row['status'],
                'title'          => (string) ($row['title'] ?? ''),
                'host_username'  => (string) ($row['host_username'] ?? ''),
                'viewers_peak'   => (int) ($row['viewers_peak'] ?? 0),
                'likes_count'    => (int) ($row['likes_count'] ?? 0),
                'started_at'     => $row['started_at'],
                'ended_at'       => $row['ended_at'],
            ];
        }

        return [
            'product'        => TrevixStreamSettings::PRODUCT,
            'active_lives'   => $activeLives,
            'active_calls'   => $activeCalls,
            'sessions_today' => $today,
            'sessions_7d'    => $week,
            'lives_by_mode'  => $byMode,
            'totals'         => [
                'likes'         => (int) ($totals['likes'] ?? 0),
                'viewers_peak'  => (int) ($totals['viewers_peak'] ?? 0),
                'unique_viewers' => (int) ($totals['unique_viewers'] ?? 0),
                'gifts_cents'   => (int) ($totals['gifts_cents'] ?? 0),
                'joins'         => (int) ($totals['joins'] ?? 0),
            ],
            'recent'         => $recent,
        ];
    }
}