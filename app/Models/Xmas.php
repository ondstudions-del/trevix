<?php
declare(strict_types=1);

namespace Trevix\Models;

/**
 * Regalos de Navidad: temporadas, árboles (uno por persona y temporada), regalos y su libro mayor.
 * El valor y la nota de un regalo pendiente solo salen de aquí hacia quien lo envió o el panel; XmasService decide
 * qué ve cada quien.
 */
final class Xmas extends Model
{
    public const STATUSES = [
        'pending'  => 'Pendiente',
        'opened'   => 'Abierto',
        'credited' => 'Acreditado',
        'refunded' => 'Reembolsado',
    ];

    private const USER_COLUMNS = 'u.id AS u_id, u.username AS u_username, u.display_name AS u_display_name,
        u.avatar_path AS u_avatar_path, u.is_verified AS u_is_verified';

    // -------------------------------------------------------------------------
    // Temporadas
    // -------------------------------------------------------------------------

    public static function seasonByYear(int $year): ?array
    {
        return self::fetchOne('SELECT * FROM xmas_seasons WHERE year = ?', [$year]);
    }

    public static function season(int $id): ?array
    {
        return self::fetchOne('SELECT * FROM xmas_seasons WHERE id = ?', [$id]);
    }

    /** La temporada más reciente que ya empezó ($now en hora local de la temporada). */
    public static function latestStarted(string $now): ?array
    {
        return self::fetchOne('SELECT * FROM xmas_seasons WHERE starts_at <= ? ORDER BY starts_at DESC LIMIT 1', [$now]);
    }

    public static function seasons(): array
    {
        return self::fetchAll('SELECT * FROM xmas_seasons ORDER BY year DESC');
    }

    public static function createSeason(int $year, string $startsAt, string $endsAt): int
    {
        self::execute(
            'INSERT INTO xmas_seasons (year, starts_at, ends_at) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE year = year',
            [$year, $startsAt, $endsAt]
        );
        return (int) self::fetchValue('SELECT id FROM xmas_seasons WHERE year = ?', [$year]);
    }

    public static function updateSeason(int $id, string $startsAt, string $endsAt, bool $enabled): void
    {
        self::execute(
            'UPDATE xmas_seasons SET starts_at = ?, ends_at = ?, is_enabled = ? WHERE id = ?',
            [$startsAt, $endsAt, $enabled ? 1 : 0, $id]
        );
    }

    /** Marca el aviso «es hora de abrir»; devuelve true solo a la primera petición que lo logra. */
    public static function claimOpenNotice(int $seasonId): bool
    {
        return self::execute(
            'UPDATE xmas_seasons SET opened_notified_at = NOW() WHERE id = ? AND opened_notified_at IS NULL',
            [$seasonId]
        ) > 0;
    }

    // -------------------------------------------------------------------------
    // Árboles
    // -------------------------------------------------------------------------

    private const TREE_SELECT = 'SELECT t.*, s.year AS season_year, ' . self::USER_COLUMNS . '
        FROM xmas_trees t
        JOIN xmas_seasons s ON s.id = t.season_id
        JOIN users u ON u.id = t.user_id';

    public static function tree(int $id): ?array
    {
        return self::fetchOne(self::TREE_SELECT . " WHERE t.id = ? AND u.status = 'active'", [$id]);
    }

    public static function treeOf(int $userId, int $seasonId): ?array
    {
        return self::fetchOne(self::TREE_SELECT . ' WHERE t.user_id = ? AND t.season_id = ?', [$userId, $seasonId]);
    }

    /** Árboles de la persona en todas las temporadas, del más reciente al más antiguo. */
    public static function treesOf(int $userId): array
    {
        return self::fetchAll(self::TREE_SELECT . ' WHERE t.user_id = ? ORDER BY s.year DESC', [$userId]);
    }

    /** @var array<int, true>|null post_id de las publicaciones con árbol, una consulta por petición. */
    private static ?array $treePosts = null;

    /** @return array<int, array> post_id => árbol (para las tarjetas del feed). */
    public static function treesByPostIds(array $postIds): array
    {
        if (self::$treePosts === null) {
            $rows = self::fetchAll('SELECT post_id FROM xmas_trees WHERE post_id IS NOT NULL');
            self::$treePosts = array_fill_keys(array_map('intval', array_column($rows, 'post_id')), true);
        }
        $ids = array_values(array_unique(array_filter(
            array_map('intval', $postIds),
            static fn (int $id) => $id > 0 && isset(self::$treePosts[$id])
        )));
        if ($ids === []) {
            return [];
        }
        $rows = self::fetchAll(
            'SELECT t.id, t.post_id, t.gifts_count, t.season_id, s.year AS season_year, s.starts_at, s.ends_at
             FROM xmas_trees t JOIN xmas_seasons s ON s.id = t.season_id
             WHERE t.post_id IN (' . implode(',', array_fill(0, count($ids), '?')) . ')',
            $ids
        );
        $out = [];
        foreach ($rows as $r) {
            $out[(int) $r['post_id']] = $r;
        }
        return $out;
    }

    public static function createTree(int $seasonId, int $userId, ?int $postId, ?string $message, ?string $cover): int
    {
        self::execute(
            'INSERT INTO xmas_trees (season_id, user_id, post_id, message, cover_path) VALUES (?, ?, ?, ?, ?)',
            [$seasonId, $userId, $postId, $message, $cover]
        );
        $id = (int) self::db()->lastInsertId();
        self::$treePosts = null;
        return $id;
    }

    public static function lockTree(int $id): ?array
    {
        return self::fetchOne('SELECT * FROM xmas_trees WHERE id = ? FOR UPDATE', [$id]);
    }

    // -------------------------------------------------------------------------
    // Regalos
    // -------------------------------------------------------------------------

    private const GIFT_SELECT = 'SELECT g.*, ' . self::USER_COLUMNS . '
        FROM xmas_gifts g
        LEFT JOIN users u ON u.id = g.sender_id';

    /** Regalos de un árbol (los más recientes primero) para dibujarlos bajo el árbol. */
    public static function giftsOfTree(int $treeId, int $limit): array
    {
        return self::fetchAll(self::GIFT_SELECT . ' WHERE g.tree_id = ? AND g.status <> \'refunded\' ORDER BY g.id DESC LIMIT ' . max(1, min(500, $limit)), [$treeId]);
    }

    public static function gift(int $id, bool $forUpdate = false): ?array
    {
        return self::fetchOne(self::GIFT_SELECT . ' WHERE g.id = ?' . ($forUpdate ? ' FOR UPDATE' : ''), [$id]);
    }

    public static function giftsOfBatch(int $senderId, string $batchKey): array
    {
        return self::fetchAll(self::GIFT_SELECT . ' WHERE g.sender_id = ? AND g.batch_key = ? ORDER BY g.batch_index', [$senderId, $batchKey]);
    }

    /** Regalos que recibió la persona (de una temporada o de todas). */
    public static function received(int $userId, ?int $seasonId, int $before, int $limit): array
    {
        $params = [$userId];
        $where = 'g.recipient_id = ? AND g.status <> \'refunded\'';
        if ($seasonId !== null) {
            $where .= ' AND g.season_id = ?';
            $params[] = $seasonId;
        }
        if ($before > 0) {
            $where .= ' AND g.id < ?';
            $params[] = $before;
        }
        $rows = self::fetchAll(self::GIFT_SELECT . " WHERE $where ORDER BY g.id DESC LIMIT " . ($limit + 1), $params);
        return ['items' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    /** Regalos que envió la persona, con el árbol y su dueño. */
    public static function sent(int $userId, int $before, int $limit): array
    {
        $rows = self::fetchAll(
            'SELECT g.*, u.id AS u_id, u.username AS u_username, u.display_name AS u_display_name,
                    u.avatar_path AS u_avatar_path, u.is_verified AS u_is_verified
             FROM xmas_gifts g JOIN users u ON u.id = g.recipient_id
             WHERE g.sender_id = ?' . ($before > 0 ? ' AND g.id < ?' : '') . '
             ORDER BY g.id DESC LIMIT ' . ($limit + 1),
            $before > 0 ? [$userId, $before] : [$userId]
        );
        return ['items' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function insertGift(array $g): int
    {
        self::execute(
            'INSERT INTO xmas_gifts (season_id, tree_id, sender_id, recipient_id, batch_key, batch_index, price_cents, commission_pct,
                                     net_cents, color, size, texture, bow, note, note_flagged, is_demo)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
                $g['season_id'], $g['tree_id'], $g['sender_id'], $g['recipient_id'], $g['batch_key'], $g['batch_index'],
                $g['price_cents'], $g['commission_pct'], $g['net_cents'], $g['color'], $g['size'], $g['texture'], $g['bow'],
                $g['note'], $g['note_flagged'] ? 1 : 0, $g['is_demo'] ? 1 : 0,
            ]
        );
        return (int) self::db()->lastInsertId();
    }

    public static function bumpTreeCount(int $treeId, int $delta): void
    {
        self::execute('UPDATE xmas_trees SET gifts_count = GREATEST(0, CAST(gifts_count AS SIGNED) + ?) WHERE id = ?', [$delta, $treeId]);
    }

    /** Pasa un regalo de pendiente a acreditado; false si ya no estaba pendiente (nunca se acredita dos veces). */
    public static function markCredited(int $id): bool
    {
        return self::execute(
            "UPDATE xmas_gifts SET status = 'credited', opened_at = COALESCE(opened_at, NOW()), credited_at = NOW()
             WHERE id = ? AND status IN ('pending', 'opened')",
            [$id]
        ) > 0;
    }

    public static function markRefunded(int $id, string $reason): bool
    {
        return self::execute(
            "UPDATE xmas_gifts SET status = 'refunded', refunded_at = NOW(), refund_reason = ? WHERE id = ? AND status = 'pending'",
            [$reason, $id]
        ) > 0;
    }

    public static function ledger(int $giftId, ?int $userId, string $kind, int $amount, ?int $walletTxId): void
    {
        self::execute(
            'INSERT INTO xmas_ledger (gift_id, user_id, kind, amount_cents, wallet_tx_id) VALUES (?, ?, ?, ?, ?)',
            [$giftId, $userId, $kind, $amount, $walletTxId]
        );
    }

    public static function lastWalletTx(): ?int
    {
        $id = (int) self::db()->lastInsertId();
        return $id > 0 ? $id : null;
    }

    // -------------------------------------------------------------------------
    // Estadísticas
    // -------------------------------------------------------------------------

    /** Cifras del árbol: regalos, personas distintas, abiertos y lo recibido (neto) de los ya abiertos. */
    public static function treeStats(int $treeId): array
    {
        $row = self::fetchOne(
            "SELECT COUNT(*) AS gifts,
                    COUNT(DISTINCT sender_id) AS participants,
                    SUM(status = 'credited') AS opened,
                    SUM(status = 'pending') AS pending,
                    COALESCE(SUM(CASE WHEN status = 'credited' THEN net_cents ELSE 0 END), 0) AS net_opened,
                    COALESCE(SUM(CASE WHEN status = 'credited' THEN price_cents ELSE 0 END), 0) AS gross_opened
             FROM xmas_gifts WHERE tree_id = ? AND status <> 'refunded'",
            [$treeId]
        );
        return array_map('intval', $row ?? []);
    }

    /** Destinatarios con regalos pendientes de una temporada (para el aviso de apertura). */
    public static function recipientsWithPending(int $seasonId): array
    {
        return array_map('intval', array_column(self::fetchAll(
            "SELECT DISTINCT recipient_id FROM xmas_gifts WHERE season_id = ? AND status = 'pending'",
            [$seasonId]
        ), 'recipient_id'));
    }

    /** Totales del panel para una temporada. */
    public static function seasonTotals(int $seasonId): array
    {
        $row = self::fetchOne(
            "SELECT COUNT(*) AS gifts,
                    COUNT(DISTINCT sender_id) AS senders,
                    COUNT(DISTINCT recipient_id) AS recipients,
                    (SELECT COUNT(*) FROM xmas_trees WHERE season_id = ?) AS trees,
                    SUM(status = 'pending') AS pending,
                    SUM(status = 'credited') AS credited,
                    SUM(status = 'refunded') AS refunded,
                    SUM(note_flagged = 1 AND status = 'pending') AS flagged,
                    COALESCE(SUM(CASE WHEN status = 'pending' AND is_demo = 0 THEN price_cents ELSE 0 END), 0) AS held,
                    COALESCE(SUM(CASE WHEN status = 'credited' AND is_demo = 0 THEN net_cents ELSE 0 END), 0) AS released,
                    COALESCE(SUM(CASE WHEN status = 'credited' AND is_demo = 0 THEN price_cents - net_cents ELSE 0 END), 0) AS commissions,
                    COALESCE(SUM(CASE WHEN status = 'refunded' AND is_demo = 0 THEN price_cents ELSE 0 END), 0) AS refunded_amount,
                    COALESCE(SUM(CASE WHEN is_demo = 0 THEN price_cents ELSE 0 END), 0) AS gross
             FROM xmas_gifts WHERE season_id = ?",
            [$seasonId, $seasonId]
        );
        return array_map('intval', $row ?? []);
    }

    /**
     * Conciliación: cada regalo real debe tener exactamente un «hold» igual a su precio, y release+commission
     * (abiertos) o refund (reembolsados) que lo cierren. Devuelve los regalos que no cuadran.
     */
    public static function reconcile(int $seasonId): array
    {
        return self::fetchAll(
            "SELECT g.id, g.status, g.price_cents, g.net_cents,
                    COALESCE(SUM(CASE WHEN l.kind = 'hold' THEN l.amount_cents END), 0) AS held,
                    COALESCE(SUM(CASE WHEN l.kind = 'release' THEN l.amount_cents END), 0) AS released,
                    COALESCE(SUM(CASE WHEN l.kind = 'commission' THEN l.amount_cents END), 0) AS commission,
                    COALESCE(SUM(CASE WHEN l.kind = 'refund' THEN l.amount_cents END), 0) AS refunded
             FROM xmas_gifts g LEFT JOIN xmas_ledger l ON l.gift_id = g.id
             WHERE g.season_id = ? AND g.is_demo = 0
             GROUP BY g.id
             HAVING held <> g.price_cents
                 OR (g.status = 'credited' AND (released <> g.net_cents OR commission <> g.price_cents - g.net_cents OR refunded <> 0))
                 OR (g.status = 'refunded' AND (refunded <> g.price_cents OR released <> 0))
                 OR (g.status = 'pending' AND (released <> 0 OR refunded <> 0))
             LIMIT 200",
            [$seasonId]
        );
    }

    /** Regalos para el panel (filtro por estado o notas marcadas), con quien envía y quien recibe. */
    public static function adminList(int $seasonId, string $filter, int $page, int $limit): array
    {
        $where = 'g.season_id = ?';
        $params = [$seasonId];
        if ($filter === 'flagged') {
            $where .= ' AND g.note_flagged = 1';
        } elseif (isset(self::STATUSES[$filter])) {
            $where .= ' AND g.status = ?';
            $params[] = $filter;
        }
        $rows = self::fetchAll(
            "SELECT g.*, su.username AS sender_username, su.display_name AS sender_name,
                    ru.username AS recipient_username, ru.display_name AS recipient_name
             FROM xmas_gifts g
             LEFT JOIN users su ON su.id = g.sender_id
             LEFT JOIN users ru ON ru.id = g.recipient_id
             WHERE $where ORDER BY g.id DESC LIMIT " . ($limit + 1) . ' OFFSET ' . ((max(1, $page) - 1) * $limit),
            $params
        );
        return ['items' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    /** Envíos sospechosos: muchas unidades de una cuenta en poco tiempo o hacia una misma persona. */
    public static function suspicious(int $seasonId): array
    {
        return self::fetchAll(
            "SELECT g.sender_id, su.username AS sender_username, g.recipient_id, ru.username AS recipient_username,
                    COUNT(*) AS gifts, SUM(g.price_cents) AS amount, MIN(g.created_at) AS first_at, MAX(g.created_at) AS last_at
             FROM xmas_gifts g
             LEFT JOIN users su ON su.id = g.sender_id
             LEFT JOIN users ru ON ru.id = g.recipient_id
             WHERE g.season_id = ? AND g.status <> 'refunded'
             GROUP BY g.sender_id, g.recipient_id
             HAVING gifts >= 25 OR amount >= 10000
             ORDER BY amount DESC LIMIT 50",
            [$seasonId]
        );
    }
}
