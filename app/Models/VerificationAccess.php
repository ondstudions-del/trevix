<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Acceso de pago para solicitar verificado sin cumplir seguidores, «Me gusta» o invitaciones (vigencia anual). */
final class VerificationAccess extends Model
{
    public static function expiresAt(int $userId): ?string
    {
        $row = self::fetchValue(
            'SELECT expires_at FROM verification_paid_access WHERE user_id = ? AND expires_at > NOW() LIMIT 1',
            [$userId]
        );
        return $row !== null && $row !== false ? (string) $row : null;
    }

    public static function hasActive(int $userId): bool
    {
        return self::expiresAt($userId) !== null;
    }

    public static function extend(int $userId, int $months, int $feeCents): void
    {
        $months = max(1, min(36, $months));
        $base = self::expiresAt($userId);
        if ($base !== null && strtotime($base) > time()) {
            $from = $base;
        } else {
            $from = date('Y-m-d H:i:s');
        }
        $expires = date('Y-m-d H:i:s', strtotime($from . " +{$months} months"));
        self::execute(
            'INSERT INTO verification_paid_access (user_id, expires_at, fee_cents) VALUES (?, ?, ?)
             ON DUPLICATE KEY UPDATE expires_at = VALUES(expires_at), fee_cents = fee_cents + VALUES(fee_cents)',
            [$userId, $expires, max(0, $feeCents)]
        );
    }
}