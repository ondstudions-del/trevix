<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Contador de visitas del portal corporativo ond-s.com. */
final class OndsSiteStats extends Model
{
    public static function snapshot(): array
    {
        $row = self::fetchOne('SELECT total_pageviews, unique_visitors, updated_at FROM onds_site_stats WHERE id = 1 LIMIT 1');
        if ($row === null) {
            return ['total_pageviews' => 0, 'unique_visitors' => 0, 'updated_at' => null];
        }
        return [
            'total_pageviews' => (int) $row['total_pageviews'],
            'unique_visitors' => (int) $row['unique_visitors'],
            'updated_at'      => $row['updated_at'],
        ];
    }

    public static function recordVisit(string $visitorKey): array
    {
        $visitorKey = hash('sha256', $visitorKey);
        $newUnique = false;
        $exists = (bool) self::fetchValue('SELECT 1 FROM onds_site_visitors WHERE visitor_key = ? LIMIT 1', [$visitorKey]);
        if (!$exists) {
            self::execute('INSERT INTO onds_site_visitors (visitor_key) VALUES (?)', [$visitorKey]);
            $newUnique = true;
        } else {
            self::execute('UPDATE onds_site_visitors SET last_seen_at = NOW() WHERE visitor_key = ?', [$visitorKey]);
        }
        if ($newUnique) {
            self::execute('UPDATE onds_site_stats SET total_pageviews = total_pageviews + 1, unique_visitors = unique_visitors + 1 WHERE id = 1');
        } else {
            self::execute('UPDATE onds_site_stats SET total_pageviews = total_pageviews + 1 WHERE id = 1');
        }
        return self::snapshot();
    }
}