<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Contadores del menú lateral en pocas consultas (evita un round-trip por sección). */
final class AdminBadgeCounts extends Model
{
    /**
     * @return array{
     *   openReports:int,pendingSongs:int,openTickets:int,pendingAppeals:int,
     *   pendingVerifications:int,pendingWallet:int,pendingAds:int,pendingEarlyAccess:int,pendingOauthApps:int
     * }
     */
    public static function all(): array
    {
        $base = [
            'openReports' => 0,
            'pendingSongs' => 0,
            'openTickets' => 0,
            'pendingAppeals' => 0,
            'pendingVerifications' => 0,
            'pendingWallet' => 0,
            'pendingAds' => 0,
            'pendingEarlyAccess' => 0,
            'pendingOauthApps' => 0,
        ];

        $sql = <<<'SQL'
SELECT
  (SELECT COUNT(DISTINCT target_type, target_id) FROM reports WHERE status IN ('open', 'reviewing')) AS openReports,
  (SELECT COUNT(*) FROM songs WHERE status = 'pending') AS pendingSongs,
  (SELECT COUNT(*) FROM support_tickets WHERE status = 'open') AS openTickets,
  (SELECT COUNT(*) FROM appeals WHERE status = 'pending') AS pendingAppeals,
  (SELECT COUNT(*) FROM verification_requests v JOIN users u ON u.id = v.user_id WHERE v.status = 'pending' AND u.status = 'active') AS pendingVerifications,
  (SELECT (SELECT COUNT(*) FROM wallet_topups WHERE status = 'pending')
         + (SELECT COUNT(*) FROM wallet_withdrawals WHERE status = 'pending')
         + (SELECT COUNT(*) FROM collaborator_applications WHERE status = 'pending')) AS pendingWallet
SQL;

        try {
            $rows = self::fetchAll($sql . ', (SELECT COUNT(*) FROM ad_campaigns WHERE status = \'pending\') AS pendingAds');
        } catch (\Throwable) {
            $rows = self::fetchAll($sql);
        }
        $row = $rows[0] ?? [];

        foreach ($base as $key => $_) {
            if (isset($row[$key])) {
                $base[$key] = (int) $row[$key];
            }
        }
        if (!isset($row['pendingAds'])) {
            $base['pendingAds'] = 0;
        }

        try {
            $base['pendingEarlyAccess'] = (int) self::fetchValue("SELECT COUNT(*) FROM android_early_access WHERE status = 'pending'");
        } catch (\Throwable) {
        }
        try {
            $base['pendingOauthApps'] = (int) self::fetchValue("SELECT COUNT(*) FROM oauth_apps WHERE status = 'pending'");
        } catch (\Throwable) {
        }
        try {
            $base['pendingVerifications'] += (int) self::fetchValue("SELECT COUNT(*) FROM entity_verification_requests WHERE status = 'pending'");
        } catch (\Throwable) {
        }

        return $base;
    }
}