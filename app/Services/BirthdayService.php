<?php
declare(strict_types=1);

namespace Trevix\Services;

use DateTimeImmutable;
use DateTimeZone;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Core\Database;
use Trevix\Core\Deferred;
use Trevix\Models\MichaelAi;
use Trevix\Models\Model;
use Trevix\Models\Notification;
use Trevix\Models\Support;

/** Carta de cumpleaños de TREVIX: una por persona y año, con un diseño y una nota elegidos al azar. */
final class BirthdayService extends Model
{
    public const DESIGNS = 6;
    public const NOTES = 8;
    private const SWEEP_EVERY = 1800;
    private const STAMP = '/storage/cache/birthday-sweep.stamp';

    private static bool $checked = false;

    private static function now(): DateTimeImmutable
    {
        return new DateTimeImmutable('now', new DateTimeZone((string) Config::get('app.timezone', 'America/Bogota')));
    }

    /** Barrido en segundo plano, como mucho cada media hora y en horario de día. */
    public static function later(): void
    {
        if (self::$checked || PHP_SAPI === 'cli') {
            return;
        }
        self::$checked = true;
        $stamp = BASE_PATH . self::STAMP;
        $last = is_file($stamp) ? (int) @filemtime($stamp) : 0;
        if (time() - $last < self::SWEEP_EVERY) {
            return;
        }
        $hour = (int) self::now()->format('G');
        if ($hour < 8 || $hour >= 22) {
            return;
        }
        if (!@touch($stamp)) {
            return;
        }
        Deferred::run(static fn () => self::run());
    }

    /** Crea las cartas de hoy que falten y avisa a cada persona. Devuelve cuántas creó. */
    public static function run(int $limit = 300): int
    {
        $now = self::now();
        $year = (int) $now->format('Y');
        $month = (int) $now->format('n');
        $days = [(int) $now->format('j')];
        if ($month === 2 && $days[0] === 28 && $now->format('L') === '0') {
            $days[] = 29;
        }
        $rows = self::fetchAll(
            "SELECT u.id FROM users u
             WHERE u.status = 'active' AND u.birth_date IS NOT NULL AND MONTH(u.birth_date) = ?
               AND DAY(u.birth_date) IN (" . implode(',', $days) . ')
               AND NOT EXISTS (SELECT 1 FROM birthday_letters b WHERE b.user_id = u.id AND b.year = ?)
             ORDER BY u.last_seen_at DESC LIMIT ' . max(1, $limit),
            [$month, $year]
        );
        $sent = 0;
        foreach ($rows as $row) {
            $uid = (int) $row['id'];
            if (Support::isAccount($uid) || MichaelAi::isAccount($uid)) {
                continue;
            }
            [$design, $note] = self::pick($uid, $year);
            $created = self::execute(
                'INSERT IGNORE INTO birthday_letters (user_id, year, design, note) VALUES (?, ?, ?, ?)',
                [$uid, $year, $design, $note]
            );
            if ($created < 1) {
                continue;
            }
            $id = (int) Database::connection()->lastInsertId();
            Notification::notifySystem($uid, 'birthday', $id, ['year' => $year]);
            $sent++;
        }
        return $sent;
    }

    /** @return array{0: int, 1: int} Al azar, sin repetir la combinación del año anterior. */
    private static function pick(int $uid, int $year): array
    {
        $last = self::fetchOne('SELECT design, note FROM birthday_letters WHERE user_id = ? AND year = ? LIMIT 1', [$uid, $year - 1]);
        $design = random_int(0, self::DESIGNS - 1);
        $note = random_int(0, self::NOTES - 1);
        if ($last !== null && (int) $last['design'] === $design) {
            $design = ($design + random_int(1, self::DESIGNS - 1)) % self::DESIGNS;
        }
        if ($last !== null && (int) $last['note'] === $note) {
            $note = ($note + random_int(1, self::NOTES - 1)) % self::NOTES;
        }
        return [$design, $note];
    }

    public static function find(int $uid, int $id): array
    {
        $row = self::fetchOne(
            'SELECT b.id, b.year, b.design, b.note, b.opened_at, b.created_at, u.display_name, u.username, u.birth_date
             FROM birthday_letters b JOIN users u ON u.id = b.user_id WHERE b.id = ? AND b.user_id = ? LIMIT 1',
            [$id, $uid]
        );
        if ($row === null) {
            throw new ActionError('Esta carta no está disponible.', 404);
        }
        if ($row['opened_at'] === null) {
            self::execute('UPDATE birthday_letters SET opened_at = NOW() WHERE id = ? AND opened_at IS NULL', [$id]);
        }
        self::execute(
            "UPDATE notifications SET read_at = NOW() WHERE user_id = ? AND type = 'birthday' AND ref_id = ? AND read_at IS NULL",
            [$uid, $id]
        );
        return [
            'id'     => (int) $row['id'],
            'year'   => (int) $row['year'],
            'design' => (int) $row['design'],
            'note'   => (int) $row['note'],
            'name'   => (string) (($row['display_name'] ?? '') !== '' ? $row['display_name'] : $row['username']),
            'first'  => $row['opened_at'] === null,
        ];
    }
}
