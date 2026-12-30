<?php
declare(strict_types=1);

namespace Trevix\Models;

final class User extends Model
{
    private const PUBLIC_COLUMNS = 'id, username, email, display_name, bio, avatar_path, avatar_caption, avatar_alt, avatar_privacy, avatar_notify_muted, avatar_updated_at,
        cover_path, cover_caption, cover_alt, cover_privacy, cover_notify_muted, cover_updated_at, birth_date,
        country, website, is_private, is_verified, is_adult, adult_label, account_type, creator_category, show_activity, read_receipts, message_privacy,
        connections_privacy, notify_follows, notify_likes, notify_comments, notify_mentions, notify_suggestions,
        notify_posts, notify_stories, notify_live, notify_communities, notify_followups, role, status, email_verified_at,
        restricted_until, restriction_reason, restriction_parts,
        last_seen_at, presence_away, followers_count, following_count, posts_count, created_at';

    public const ACCOUNT_TYPES = ['personal' => 'Cuenta normal', 'creator' => 'Creador'];

    /** Categorías de creador. Solo 'music_artist' activa la sección Artista; 'developer' las apps OAuth. */
    public const CREATOR_CATEGORIES = [
        'music_artist' => 'Artista musical',
        'influencer'   => 'Influencer',
        'blogger'      => 'Blogger',
        'developer'    => 'Desarrollador',
        'stream'       => 'Stream',
        'other'        => 'Otro',
    ];

    /** La cuenta puede publicar música (creador con categoría Artista musical). */
    public static function isMusicArtist(?array $user): bool
    {
        return ($user['account_type'] ?? '') === 'creator' && ($user['creator_category'] ?? '') === 'music_artist';
    }

    /** Creadores de contenido: tienen listas de reproducción y no publican hilos. */
    public static function isCreator(?array $user): bool
    {
        return ($user['account_type'] ?? '') === 'creator';
    }

    /** Etiqueta pública del tipo de cuenta, o null si es una cuenta normal. */
    public static function creatorLabel(?array $user): ?string
    {
        if (($user['account_type'] ?? '') !== 'creator') {
            return null;
        }
        return t(self::CREATOR_CATEGORIES[$user['creator_category'] ?? ''] ?? 'Creador');
    }

    /** Creador con categoría Desarrollador: puede registrar apps OAuth. */
    public static function isDeveloper(?array $user): bool
    {
        return self::isCreator($user) && ($user['creator_category'] ?? '') === 'developer';
    }

    /** Creador con categoría Stream: puede emitir lives. */
    public static function isStreamer(?array $user): bool
    {
        return self::isCreator($user) && ($user['creator_category'] ?? '') === 'stream';
    }

    /** Preferencia de aviso que controla cada tipo de notificación. */
    public const NOTIFY_COLUMNS = [
        'follow'          => 'notify_follows',
        'follow_accepted' => 'notify_follows',
        'like'            => 'notify_likes',
        'comment_like'    => 'notify_likes',
        'note_like'       => 'notify_likes',
        'story_reaction'  => 'notify_likes',
        'share'           => 'notify_likes',
        'profile_photo_like' => 'notify_likes',
        'comment'         => 'notify_comments',
        'reply'           => 'notify_comments',
        'profile_photo_comment' => 'notify_comments',
        'mention'         => 'notify_mentions',
        'story_mention'   => 'notify_mentions',
        'event_going'     => 'notify_likes',
        'featured'        => 'notify_likes',
        'thread_reply'       => 'notify_comments',
        'community'          => 'notify_communities',
        'community_request'  => 'notify_communities',
        'community_accepted' => 'notify_communities',
        'community_invite'   => 'notify_communities',
        'community_comment'  => 'notify_communities',
        'community_joined'   => 'notify_communities',
        'community_role'     => 'notify_communities',
        'suggest_user'       => 'notify_suggestions',
        'suggest_community'  => 'notify_suggestions',
        'suggest_group'      => 'notify_suggestions',
        'suggest_post'       => 'notify_suggestions',
        'friend_post'        => 'notify_posts',
        'friend_story'       => 'notify_stories',
        'group_added'        => 'notify_communities',
        'group_request'      => 'notify_communities',
        'group_accepted'     => 'notify_communities',
        'group_admin'        => 'notify_communities',
        'group_moderator'    => 'notify_communities',
        'live_started'       => 'notify_live',
    ];

    public const MESSAGE_PRIVACY = ['everyone', 'following', 'nobody'];

    /** Quién puede ver las listas de seguidores y siguiendo. */
    public const CONNECTIONS_PRIVACY = ['everyone', 'followers', 'nobody'];

    public static function findActiveById(int $id): ?array
    {
        return self::fetchOne(
            'SELECT ' . self::PUBLIC_COLUMNS . " FROM users WHERE id = ? AND status = 'active' LIMIT 1",
            [$id]
        );
    }

    /**
     * Usuario activo junto con su hash, para validar la huella de la sesión,
     * y los avisos de la navegación: solicitudes pendientes, notificaciones y chats sin leer.
     */
    public static function findForSession(int $id): ?array
    {
        $user = self::fetchOne(
            'SELECT ' . self::PUBLIC_COLUMNS . ", phone, locale, password_hash,
                (SELECT COUNT(*) FROM follow_requests fr WHERE fr.target_id = users.id AND fr.status = 'pending') AS pending_requests
             FROM users WHERE id = ? AND status = 'active' LIMIT 1",
            [$id]
        );
        if ($user === null) {
            return null;
        }
        $user['unread_notifications'] = Notification::unreadCount($id);
        $user['unread_messages'] = Conversation::unreadCount($id);
        return $user;
    }

    public static function updateActivityPrivacy(int $id, int $showActivity, int $readReceipts, string $messagePrivacy, ?string $connectionsPrivacy = null): void
    {
        if ($connectionsPrivacy !== null) {
            self::execute(
                'UPDATE users SET show_activity = ?, read_receipts = ?, message_privacy = ?, connections_privacy = ? WHERE id = ?',
                [$showActivity, $readReceipts, $messagePrivacy, $connectionsPrivacy, $id]
            );
        } else {
            self::execute(
                'UPDATE users SET show_activity = ?, read_receipts = ?, message_privacy = ? WHERE id = ?',
                [$showActivity, $readReceipts, $messagePrivacy, $id]
            );
        }
        self::$receipts[$id] = $readReceipts === 1;
    }

    /**
     * Si $viewerId puede ver las listas de seguidores/siguiendo de $profile.
     * everyone = cualquiera autenticado (con can_view de contenido); followers = quien ya sigue; nobody = solo el dueño.
     */
    public static function canViewConnections(array $profile, int $viewerId, bool $viewerFollows = false): bool
    {
        if ((int) ($profile['id'] ?? 0) === $viewerId) {
            return true;
        }
        $privacy = ($profile['connections_privacy'] ?? 'everyone') ?: 'everyone';
        return match ($privacy) {
            'nobody'    => false,
            'followers' => $viewerFollows,
            default     => true,
        };
    }

    /** @var array<int, bool> */
    private static array $receipts = [];

    /**
     * La cuenta comparte la confirmación de lectura. Es recíproca: quien la desactiva no muestra que vio los mensajes
     * ni ve quién vio los suyos.
     */
    public static function readReceipts(int $id): bool
    {
        return self::$receipts[$id] ??= (bool) self::fetchValue('SELECT read_receipts FROM users WHERE id = ?', [$id]);
    }

    /** @param array<string,int> $prefs columna notify_* => 0|1 */
    public const ADS_COLUMNS = ['ads_personalized', 'ads_feed', 'ads_profile', 'ads_stories', 'ads_reels', 'ads_community'];

    public static function updateAdPrefs(int $id, array $prefs): void
    {
        $sets = [];
        $params = [];
        foreach ($prefs as $column => $value) {
            if (in_array($column, self::ADS_COLUMNS, true)) {
                $sets[] = $column . ' = ?';
                $params[] = $value ? 1 : 0;
            }
        }
        if ($sets === []) {
            return;
        }
        $params[] = $id;
        self::execute('UPDATE users SET ' . implode(', ', $sets) . ' WHERE id = ?', $params);
    }

    public static function updateNotificationPrefs(int $id, array $prefs): void
    {
        $allowed = array_unique(array_merge(array_values(self::NOTIFY_COLUMNS), ['notify_suggestions', 'notify_followups']));
        $sets = [];
        $params = [];
        foreach ($prefs as $column => $value) {
            if (in_array($column, $allowed, true)) {
                $sets[] = $column . ' = ?';
                $params[] = $value ? 1 : 0;
            }
        }
        if ($sets === []) {
            return;
        }
        $params[] = $id;
        self::execute('UPDATE users SET ' . implode(', ', $sets) . ' WHERE id = ?', $params);
    }

    /** La persona tiene actividad reciente y permite mostrarla. */
    public static function isOnline(array $user): bool
    {
        if (empty($user['show_activity']) || empty($user['last_seen_at']) || !empty($user['presence_away'])) {
            return false;
        }
        $seen = strtotime((string) $user['last_seen_at']);
        return $seen !== false && time() - $seen <= (int) \Trevix\Core\Config::get('app.presence_window', 40);
    }

    /** Datos mínimos de una cuenta no eliminada para acciones de seguimiento y bloqueo. */
    public static function findForRelation(int $id): ?array
    {
        return self::fetchOne(
            "SELECT id, username, display_name, is_private, status, followers_count FROM users WHERE id = ? AND status <> 'deleted' LIMIT 1",
            [$id]
        );
    }

    public static function followersCount(int $id): int
    {
        return (int) self::fetchValue('SELECT followers_count FROM users WHERE id = ?', [$id]);
    }

    public static function setPrivate(int $id, bool $private): void
    {
        self::execute('UPDATE users SET is_private = ? WHERE id = ?', [$private ? 1 : 0, $id]);
    }

    /** Moderación: marca o quita el perfil como +18 / contenido explícito. */
    public static function setAdultFlag(int $id, bool $on, string $label = 'adult'): bool
    {
        $label = $label === 'explicit' ? 'explicit' : 'adult';
        if (!$on) {
            return self::execute('UPDATE users SET is_adult = 0, adult_label = NULL WHERE id = ?', [$id]) > 0;
        }
        return self::execute('UPDATE users SET is_adult = 1, adult_label = ? WHERE id = ?', [$label, $id]) > 0;
    }

    /**
     * Búsqueda de personas (usuario, nombre, biografía, ciudad pública e intereses), ordenada por coincidencia y
     * cercanía con quien busca. Ver People::search.
     *
     * @return array{users: list<array>, hasMore: bool}
     */
    public static function search(int $viewerId, string $term, int $page, int $limit): array
    {
        return People::search($viewerId, $term, $page, $limit);
    }

    public static function passwordHash(int $id): ?string
    {
        $hash = self::fetchValue('SELECT password_hash FROM users WHERE id = ? LIMIT 1', [$id]);
        return is_string($hash) ? $hash : null;
    }

    /** Cuenta a la que se puede enviar un enlace de recuperación. */
    public static function findForPasswordReset(string $email): ?array
    {
        return self::fetchOne(
            "SELECT id, email, display_name FROM users WHERE email = ? AND status <> 'deleted' LIMIT 1",
            [mb_strtolower($email)]
        );
    }

    public static function findBasicById(int $id): ?array
    {
        return self::fetchOne(
            "SELECT id, username, email, display_name, email_verified_at, avatar_path, cover_path FROM users WHERE id = ? AND status <> 'deleted' LIMIT 1",
            [$id]
        );
    }

    public static function findByUsername(string $username): ?array
    {
        return self::fetchOne(
            'SELECT ' . self::PUBLIC_COLUMNS . " FROM users WHERE username = ? AND status <> 'deleted' LIMIT 1",
            [mb_strtolower($username)]
        );
    }

    public static function follows(int $followerId, int $followingId): bool
    {
        return (bool) self::fetchValue(
            'SELECT 1 FROM follows WHERE follower_id = ? AND following_id = ? LIMIT 1',
            [$followerId, $followingId]
        );
    }

    /** Hay un bloqueo entre ambos usuarios, en cualquier dirección. */
    public static function blockedBetween(int $a, int $b): bool
    {
        return (bool) self::fetchValue(
            'SELECT 1 FROM blocks WHERE (blocker_id = ? AND blocked_id = ?) OR (blocker_id = ? AND blocked_id = ?) LIMIT 1',
            [$a, $b, $b, $a]
        );
    }

    /** Datos necesarios para autenticar, buscando por correo o nombre de usuario. */
    public static function findForLogin(string $identifier): ?array
    {
        $identifier = mb_strtolower(trim($identifier));
        $column = str_contains($identifier, '@') ? 'email' : 'username';

        return self::fetchOne(
            'SELECT id, password_hash, role, status, suspended_until, suspension_reason FROM users WHERE ' . $column . " = ? AND status <> 'deleted' LIMIT 1",
            [$identifier]
        );
    }

    public static function usernameExists(string $username, ?int $exceptId = null): bool
    {
        return (bool) self::fetchValue('SELECT 1 FROM users WHERE username = ? AND id <> ? LIMIT 1', [$username, $exceptId ?? 0]);
    }

    public static function emailExists(string $email, ?int $exceptId = null): bool
    {
        return (bool) self::fetchValue('SELECT 1 FROM users WHERE email = ? AND id <> ? LIMIT 1', [$email, $exceptId ?? 0]);
    }

    /** @param array{username:string, email:string, password_hash:string, display_name:string, birth_date:string, invited_by_user_id?:int|null} $data */
    public static function create(array $data): int
    {
        $inviter = isset($data['invited_by_user_id']) ? (int) $data['invited_by_user_id'] : null;
        self::execute(
            'INSERT INTO users (username, email, password_hash, display_name, birth_date, invited_by_user_id, last_seen_at)
             VALUES (?, ?, ?, ?, ?, ?, NOW())',
            [$data['username'], $data['email'], $data['password_hash'], $data['display_name'], $data['birth_date'], $inviter > 0 ? $inviter : null]
        );
        return (int) self::db()->lastInsertId();
    }

    /** Cuenta activa que invitó por enlace de registro (username en ref). */
    public static function resolveInviterId(?string $username): ?int
    {
        $username = mb_strtolower(trim((string) $username));
        if ($username === '' || !preg_match('/^[a-z0-9_.]{3,30}$/', $username)) {
            return null;
        }
        $id = self::fetchValue("SELECT id FROM users WHERE username = ? AND status = 'active' LIMIT 1", [$username]);
        return $id !== null && $id !== false ? (int) $id : null;
    }

    public static function referralCount(int $userId): int
    {
        return (int) self::fetchValue(
            "SELECT COUNT(*) FROM users WHERE invited_by_user_id = ? AND status = 'active'",
            [$userId]
        );
    }

    public static function updatePasswordHash(int $id, string $hash): void
    {
        self::execute('UPDATE users SET password_hash = ? WHERE id = ?', [$hash, $id]);
    }

    /** Reactiva cuentas desactivadas por su dueño o con suspensión vencida. */
    public static function reactivate(int $id): void
    {
        self::execute(
            "UPDATE users SET status = 'active', suspended_until = NULL, suspension_reason = NULL WHERE id = ?",
            [$id]
        );
    }

    public static function touchLastSeen(int $id): void
    {
        self::execute('UPDATE users SET last_seen_at = NOW(), presence_away = 0 WHERE id = ?', [$id]);
    }

    /**
     * Actividad de la app o la web en primer plano: renueva «en línea» como máximo cada 10 segundos. Tras salir,
     * las peticiones que aún llegaban no la reactivan; solo lo hace la señal explícita ($explicit).
     */
    public static function touchPresence(array $user, bool $explicit = false): void
    {
        if (empty($user['show_activity'])) {
            return;
        }
        $seen = !empty($user['last_seen_at']) ? strtotime((string) $user['last_seen_at']) : false;
        $age = $seen === false ? PHP_INT_MAX : time() - $seen;
        if ($explicit || $age >= 10) {
            self::touchLastSeen((int) $user['id']);
        }
    }

    /** La persona cerró la app o la pestaña: deja de verse «en línea» al instante y se guarda la hora real. */
    public static function markAway(int $id): void
    {
        self::execute(
            'UPDATE users SET last_seen_at = IF(presence_away = 0 AND last_seen_at >= NOW() - INTERVAL ? SECOND, NOW(), last_seen_at),
                presence_away = 1 WHERE id = ?',
            [(int) \Trevix\Core\Config::get('app.presence_window', 40), $id]
        );
    }

    /** Reacciones rápidas del chat de la persona (users.chat_reactions); por defecto las de app.chat.reactions. */
    public static function chatReactions(int $id): array
    {
        $default = array_values((array) \Trevix\Core\Config::get('app.chat.reactions', ['❤️']));
        try {
            $raw = self::fetchValue('SELECT chat_reactions FROM users WHERE id = ? LIMIT 1', [$id]);
        } catch (\Throwable) {
            return $default;
        }
        $list = is_string($raw) && $raw !== '' ? json_decode($raw, true) : null;
        return is_array($list) && $list !== [] ? array_values(array_filter($list, 'is_string')) : $default;
    }

    /** Guarda las reacciones rápidas (null vuelve a las predeterminadas). */
    public static function saveChatReactions(int $id, ?array $reactions): void
    {
        self::execute('UPDATE users SET chat_reactions = ? WHERE id = ?', [
            $reactions !== null ? json_encode(array_values($reactions), JSON_UNESCAPED_UNICODE) : null, $id,
        ]);
    }

    /**
     * @param array{display_name:string, username:string, bio:?string, website:?string, country:?string,
     *              birth_date:?string, is_private:int, avatar_path:?string, cover_path:?string,
     *              account_type:string, creator_category:?string} $data
     */
    public static function updateProfile(int $id, array $data): void
    {
        self::execute(
            'UPDATE users SET display_name = ?, username = ?, bio = ?, website = ?, country = ?, birth_date = ?,
                 is_private = ?, avatar_path = ?, cover_path = ?, account_type = ?, creator_category = ? WHERE id = ?',
            [
                $data['display_name'], $data['username'], $data['bio'], $data['website'], $data['country'],
                $data['birth_date'], $data['is_private'], $data['avatar_path'], $data['cover_path'],
                $data['account_type'], $data['creator_category'], $id,
            ]
        );
    }

    public static function setBirthDate(int $id, string $date): void
    {
        self::execute('UPDATE users SET birth_date = ? WHERE id = ?', [$date, $id]);
    }

    public static function updateUsername(int $id, string $username): void
    {
        self::execute('UPDATE users SET username = ? WHERE id = ?', [$username, $id]);
    }

    /** El nuevo correo queda verificado porque se confirmó desde un enlace enviado a esa dirección. */
    public static function updateEmail(int $id, string $email): void
    {
        self::execute('UPDATE users SET email = ?, email_verified_at = NOW() WHERE id = ?', [$email, $id]);
    }

    /** Idioma de la interfaz elegido por la persona (es, en). */
    public static function setLocale(int $id, string $locale): void
    {
        self::execute('UPDATE users SET locale = ? WHERE id = ? AND NOT (locale <=> ?)', [$locale, $id, $locale]);
    }

    /** Teléfono de la cuenta (privado; solo lo ven la persona y el equipo). null lo quita. */
    public static function setPhone(int $id, ?string $phone): void
    {
        self::execute('UPDATE users SET phone = ? WHERE id = ?', [$phone, $id]);
    }

    /**
     * Cambios del panel de administración: solo las columnas indicadas (ya validadas).
     * @param array<string, mixed> $fields display_name, username, email, phone, email_verified_at
     */
    public static function adminUpdate(int $id, array $fields): void
    {
        $allowed = ['display_name', 'username', 'email', 'phone', 'email_verified_at'];
        $fields = array_intersect_key($fields, array_flip($allowed));
        if ($fields === []) {
            return;
        }
        $sets = implode(', ', array_map(static fn (string $column): string => $column . ' = ?', array_keys($fields)));
        self::execute('UPDATE users SET ' . $sets . ' WHERE id = ?', [...array_values($fields), $id]);
    }

    public static function markEmailVerified(int $id): void
    {
        self::execute('UPDATE users SET email_verified_at = COALESCE(email_verified_at, NOW()) WHERE id = ?', [$id]);
    }

    public static function deactivate(int $id): void
    {
        self::execute("UPDATE users SET status = 'deactivated' WHERE id = ? AND status = 'active'", [$id]);
    }

    /** Eliminación definitiva: las claves foráneas borran en cascada el contenido del usuario. */
    public static function deletePermanently(int $id): void
    {
        self::execute('DELETE FROM users WHERE id = ?', [$id]);
    }

    // -------------------------------------------------------------------------
    // Panel de administración
    // -------------------------------------------------------------------------

    public const ROLE_LABELS = ['user' => 'Usuario', 'moderator' => 'Moderador', 'admin' => 'Administrador'];
    public const STATUS_LABELS = ['active' => 'Activa', 'suspended' => 'Suspendida', 'deactivated' => 'Desactivada', 'pending_deletion' => 'En eliminación'];

    private const ADMIN_COLUMNS = 'u.id, u.username, u.email, u.display_name, u.avatar_path, u.cover_path, u.bio, u.role, u.status,
        u.suspended_until, u.suspension_reason, u.restricted_until, u.restriction_reason, u.restriction_parts,
        u.is_verified, u.is_private, u.email_verified_at, u.posts_count,
        u.followers_count, u.following_count, u.last_seen_at, u.created_at, u.phone, u.locale,
        u.deletion_requested_at, u.deletion_purge_at, u.deletion_source, u.deletion_reason, u.legal_hold_at, u.legal_hold_reason';

    /**
     * Cuentas no eliminadas, de la más reciente a la más antigua, filtradas por texto, rol y estado.
     * @return array{users: list<array>, hasMore: bool}
     */
    public static function adminList(string $term, ?string $role, ?string $status, int $page, int $limit): array
    {
        $where = ["u.status <> 'deleted'"];
        $params = [];
        $term = mb_strtolower(trim(ltrim(trim($term), '@')));
        if ($term !== '') {
            $like = '%' . self::likeEscape($term) . '%';
            $where[] = '(u.username LIKE ? OR u.display_name LIKE ? OR u.email LIKE ?)';
            array_push($params, $like, $like, $like);
        }
        if ($role !== null) {
            $where[] = 'u.role = ?';
            $params[] = $role;
        }
        if ($status === 'restricted') {
            $where[] = 'u.restricted_until > NOW()';
        } elseif ($status !== null) {
            $where[] = 'u.status = ?';
            $params[] = $status;
        }
        $limit = max(1, min(100, $limit));
        $page = max(1, $page);
        $rows = self::fetchAll(
            'SELECT ' . self::ADMIN_COLUMNS . ",
                    (SELECT COUNT(*) FROM reports r WHERE r.target_type = 'user' AND r.target_id = u.id AND r.status IN ('open', 'reviewing')) AS open_reports
             FROM users u WHERE " . implode(' AND ', $where) . '
             ORDER BY u.id DESC LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit),
            $params
        );
        return ['users' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function findForAdmin(int $id): ?array
    {
        return self::fetchOne('SELECT ' . self::ADMIN_COLUMNS . " FROM users u WHERE u.id = ? AND u.status <> 'deleted' LIMIT 1", [$id]);
    }

    /** $until null = suspensión sin fecha de fin. Las sesiones abiertas dejan de valer al instante. */
    public static function suspend(int $id, ?string $until, string $reason): bool
    {
        return self::execute(
            "UPDATE users SET status = 'suspended', suspended_until = ?, suspension_reason = ?
             WHERE id = ? AND status IN ('active', 'deactivated', 'suspended')",
            [$until, $reason, $id]
        ) > 0;
    }

    public static function unsuspend(int $id): bool
    {
        return self::execute(
            "UPDATE users SET status = 'active', suspended_until = NULL, suspension_reason = NULL WHERE id = ? AND status = 'suspended'",
            [$id]
        ) > 0;
    }

    /**
     * Restricción parcial: la cuenta sigue activa, pero no puede usar las partes indicadas hasta $until.
     *
     * @param list<string> $parts
     */
    public static function restrict(int $id, string $until, string $reason, array $parts): bool
    {
        return self::execute(
            'UPDATE users SET restricted_until = ?, restriction_reason = ?, restriction_parts = ?
             WHERE id = ? AND status = \'active\'',
            [$until, $reason, json_encode(array_values($parts), JSON_UNESCAPED_UNICODE), $id]
        ) > 0;
    }

    public static function clearRestriction(int $id): bool
    {
        return self::execute(
            'UPDATE users SET restricted_until = NULL, restriction_reason = NULL, restriction_parts = NULL WHERE id = ?',
            [$id]
        ) > 0;
    }

    public static function setRole(int $id, string $role): bool
    {
        return self::execute("UPDATE users SET role = ? WHERE id = ? AND status <> 'deleted'", [$role, $id]) > 0;
    }

    public static function setVerified(int $id, bool $verified): bool
    {
        return self::execute('UPDATE users SET is_verified = ? WHERE id = ?', [$verified ? 1 : 0, $id]) > 0;
    }

    public static function activeAdminCount(): int
    {
        return (int) self::fetchValue("SELECT COUNT(*) FROM users WHERE role = 'admin' AND status = 'active'");
    }
}
