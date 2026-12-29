<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use Trevix\Api\Present;
use Trevix\Core\ActionError;
use Trevix\Core\Database;
use Trevix\Models\AuditLog;
use Trevix\Models\Group;
use Trevix\Models\GroupDeletion;
use Trevix\Models\Notification;
use Trevix\Models\RateLimit;
use Trevix\Models\User;

/**
 * Eliminación de un grupo: su creador la pide, el grupo se cierra para todos y queda en revisión del equipo.
 * Un administrador revisa el contenido y decide: sin sanción, restricción parcial, suspensión o eliminación de
 * las cuentas del creador, los administradores y los moderadores. Después el grupo se borra con todo su contenido.
 */
final class GroupDeletionService
{
    public const DECISIONS = ['clean', 'restrict', 'suspend', 'delete'];

    public const CATEGORIES = [
        'illegal'    => 'Contenido ilegal',
        'explicit'   => 'Contenido explícito',
        'violence'   => 'Violencia',
        'harassment' => 'Acoso u odio',
        'scam'       => 'Estafa o spam',
        'other'      => 'Otra infracción',
    ];

    /** Solo el creador (dueño actual) del grupo. */
    public static function request(int $uid, array $group): void
    {
        if ($group['viewer_role'] !== 'owner') {
            throw new ActionError('Solo el creador del grupo puede eliminarlo.', 403);
        }
        $key = 'user:' . $uid;
        Guard::rateLimit('group_action', $key, 'Hiciste demasiadas acciones en grupos. Espera un momento.');
        RateLimit::hit('group_action', $key);
        $groupId = (int) $group['id'];
        $members = Database::transaction(static function () use ($group, $groupId, $uid): array {
            GroupDeletion::lockGroup($groupId);
            if (Group::role($groupId, $uid) !== 'owner') {
                throw new ActionError('Este grupo no existe o ya no participas en él.', 404);
            }
            $members = Group::memberIds($groupId);
            GroupDeletion::create($group, $uid, count($members), GroupDeletion::staffOf($groupId));
            return $members;
        });
        $name = (string) ($group['title'] ?? '');
        foreach ($members as $memberId) {
            if ($memberId !== $uid) {
                Notification::notifySystem($memberId, 'group_deleted', $groupId, ['name' => $name, 'action' => 'closed']);
            }
        }
    }

    public static function find(int $id): array
    {
        return ($id > 0 ? GroupDeletion::find($id) : null) ?? throw new ActionError('Esta revisión no existe.', 404);
    }

    /** @return list<array{id:int, role:string}> */
    private static function staff(array $review): array
    {
        $staff = json_decode((string) $review['staff'], true);
        return is_array($staff) ? $staff : [];
    }

    public static function summary(array $r): array
    {
        $decode = static fn (?string $v): array => $v !== null && is_array($d = json_decode($v, true)) ? $d : [];
        return [
            'id'             => (int) $r['id'],
            'group_id'       => (int) $r['group_id'],
            'title'          => (string) ($r['title'] ?? ''),
            'description'    => $r['description'] ?? null,
            'avatar_url'     => Present::file($r['avatar_path'] ?? null),
            'cover_url'      => Present::file($r['cover_path'] ?? null),
            'e2ee'           => !empty($r['e2ee']),
            'members_count'  => (int) $r['members_count'],
            'staff_count'    => count(self::staff($r)),
            'status'         => (string) $r['status'],
            'decision'       => $r['decision'],
            'category'       => $r['category'],
            'reason'         => $r['reason'],
            'parts'          => $decode($r['parts']),
            'duration_hours' => $r['duration_hours'] !== null ? (int) $r['duration_hours'] : null,
            'sanctioned'     => $decode($r['sanctioned']),
            'requester'      => $r['requester_username'] !== null ? [
                'id'           => (int) $r['requested_by'],
                'username'     => (string) $r['requester_username'],
                'display_name' => (string) $r['requester_name'],
                'avatar_url'   => Present::file($r['requester_avatar']),
            ] : null,
            'reviewer_username' => $r['reviewer_username'],
            'created_at'     => Present::date($r['created_at']),
            'reviewed_at'    => Present::date($r['reviewed_at']),
            'group_created_at' => Present::date($r['group_created_at'] ?? null),
        ];
    }

    public static function detail(array $actor, array $review): array
    {
        $staff = [];
        foreach (self::staff($review) as $s) {
            $user = User::findForAdmin((int) $s['id']);
            if ($user === null) {
                continue;
            }
            $staff[] = Present::user($user) + [
                'group_role' => (string) $s['role'],
                'status'     => (string) $user['status'],
                'can_act'    => Moderation::canActOnUser($actor, $user),
            ];
        }
        $groupId = (int) ($review['conversation_id'] ?? 0);
        return self::summary($review) + [
            'staff'      => $staff,
            'counts'     => $groupId > 0 ? GroupDeletion::counts($groupId) : ['messages' => 0, 'media' => 0, 'encrypted' => 0],
            'categories' => array_map('t', self::CATEGORIES),
        ];
    }

    private static function pendingGroup(array $review): int
    {
        $groupId = (int) ($review['conversation_id'] ?? 0);
        if ($review['status'] !== 'pending' || $groupId < 1) {
            throw new ActionError('Este grupo ya fue revisado y eliminado.', 409);
        }
        return $groupId;
    }

    /** Contenido del grupo para la revisión. Los mensajes cifrados se abren con la copia de las claves del chat. */
    public static function messages(array $review, int $before, bool $mediaOnly): array
    {
        $groupId = self::pendingGroup($review);
        $page = GroupDeletion::messages($groupId, $before, 40, $mediaOnly);
        $reader = (int) ($review['requested_by'] ?? 0);
        $items = array_map(static fn (array $m) => self::presentMessage((int) $review['id'], $reader, $m), $page['messages']);
        $last = end($page['messages']);
        return ['messages' => $items, 'before' => $page['hasMore'] && $last !== false ? (int) $last['id'] : null];
    }

    private static function presentMessage(int $reviewId, int $reader, array $m): array
    {
        $encrypted = $m['e2ee_epoch'] !== null;
        $opened = $encrypted ? E2eeEscrow::opened($reader ?: (int) $m['sender_id'], $m) : null;
        $body = $encrypted ? (string) ($opened['b'] ?? '') : (string) ($m['body'] ?? '');
        $path = $m['media_path'] ?? null;
        $mime = (string) ($m['media_mime'] ?? '');
        $media = null;
        if ($path !== null && $path !== '' && ($m['media_cleared_at'] ?? null) === null) {
            $url = absolute_url('api/v1/admin/group-deletions/' . $reviewId . '/media/' . (int) $m['id']);
            if ($encrypted) {
                $file = is_array($opened['f'] ?? null) ? $opened['f'] : null;
                if ($file !== null) {
                    $mime = (string) ($file['m'] ?? '');
                    $media = ['url' => $url, 'mime' => $mime, 'auth' => true, 'poster_url' => null];
                }
            } elseif (MediaUpload::isProtected($path)) {
                $media = ['url' => $url, 'mime' => $mime, 'auth' => true, 'poster_url' => null];
            } else {
                $media = ['url' => Present::file($path), 'mime' => $mime, 'auth' => false, 'poster_url' => Present::file($m['media_poster'] ?? null)];
            }
            if ($media !== null) {
                $media['kind'] = match (true) {
                    str_starts_with($mime, 'image/') => 'image',
                    str_starts_with($mime, 'video/') => 'video',
                    str_starts_with($mime, 'audio/') => 'audio',
                    default                          => 'file',
                };
            }
        }
        $gif = $m['gif_url'] ?? null;
        if ($encrypted && is_array($opened['g'] ?? null)) {
            $gif = (string) ($opened['g']['url'] ?? '') ?: null;
        }
        $location = $m['location_name'] ?? null;
        if ($encrypted && is_array($opened['l'] ?? null)) {
            $location = (string) ($opened['l']['name'] ?? '') ?: null;
        }
        $poll = $m['poll'] !== null ? json_decode((string) $m['poll'], true) : null;
        return [
            'id'         => (int) $m['id'],
            'sender'     => $m['sender_username'] !== null ? [
                'id'           => (int) $m['sender_id'],
                'username'     => (string) $m['sender_username'],
                'display_name' => (string) $m['sender_name'],
                'avatar_url'   => Present::file($m['sender_avatar']),
                'is_verified'  => !empty($m['sender_verified']),
            ] : null,
            'body'       => $body,
            'locked'     => $encrypted && $opened === null,
            'view_once'  => !empty($m['view_once']),
            'media'      => $media,
            'gif_url'    => $gif !== null && str_starts_with((string) $gif, 'https://') ? $gif : null,
            'location'   => $location,
            'poll'       => is_array($poll) ? ['q' => (string) ($poll['q'] ?? ''), 'opts' => array_values(array_map('strval', (array) ($poll['opts'] ?? [])))] : null,
            'shared_post_id' => $m['shared_post_id'] !== null
                ? (int) $m['shared_post_id']
                : (is_array($opened['p'] ?? null) && !empty($opened['p']['id']) ? (int) $opened['p']['id'] : null),
            'created_at' => Present::date($m['created_at']),
        ];
    }

    /** @return array{path:string, mime:string, temp:bool} */
    public static function media(array $review, int $messageId): array
    {
        $groupId = self::pendingGroup($review);
        $m = GroupDeletion::message($groupId, $messageId);
        $path = (string) ($m['media_path'] ?? '');
        if ($m === null || $path === '' || !is_file(BASE_PATH . '/' . $path)) {
            throw new ActionError('Este archivo ya no está disponible.', 404);
        }
        if ($m['e2ee_epoch'] !== null) {
            return E2eeEscrow::openMedia((int) ($review['requested_by'] ?? 0) ?: (int) $m['sender_id'], $m)
                ?? throw new ActionError('Este archivo ya no está disponible.', 404);
        }
        return ['path' => BASE_PATH . '/' . $path, 'mime' => (string) ($m['media_mime'] ?: 'application/octet-stream'), 'temp' => false];
    }

    /**
     * Resuelve la revisión, aplica la sanción y borra el grupo.
     *
     * @param list<string> $parts
     * @return array{sanctioned:int, skipped:int}
     */
    public static function resolve(array $actor, array $review, string $decision, string $category, string $reason, array $parts, int $hours, int $days): array
    {
        if (!Moderation::isAdmin($actor)) {
            throw new DomainException('Esta acción es exclusiva de los administradores.');
        }
        if (!in_array($decision, self::DECISIONS, true)) {
            throw new DomainException('Elige una decisión válida.');
        }
        $groupId = self::pendingGroup($review);
        $reason = trim($reason);
        $duration = null;
        if ($decision === 'clean') {
            $category = '';
            $reason = '';
            $parts = [];
        } else {
            if (!isset(self::CATEGORIES[$category])) {
                throw new DomainException('Elige qué norma incumple el grupo.');
            }
            if (mb_strlen($reason) < 5) {
                throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
            }
            if ($decision === 'restrict') {
                $parts = array_values(array_unique(array_filter(array_map('strval', $parts), static fn (string $p) => isset(Guard::RESTRICT_PARTS[$p]))));
                if ($parts === []) {
                    throw new DomainException('Elige al menos una parte a restringir (mensajes, publicaciones, etc.).');
                }
                if ($hours < 1 || $hours > 24 * 365) {
                    throw new DomainException('Elige una duración entre 1 hora y 365 días.');
                }
                $duration = $hours;
            } else {
                $parts = [];
            }
            if ($decision === 'suspend') {
                if ($days < 0 || $days > 3650) {
                    throw new DomainException('Elige una duración válida.');
                }
                $duration = $days > 0 ? $days * 24 : null;
            }
        }

        $id = (int) $review['id'];
        $title = (string) ($review['title'] ?? '');
        $note = $decision === 'clean' ? '' : mb_strimwidth('Grupo «' . $title . '» · ' . self::CATEGORIES[$category] . ': ' . $reason, 0, 255, '…');
        if (!GroupDeletion::resolve($id, (int) $actor['id'], $decision, $category !== '' ? $category : null, $reason !== '' ? $reason : null, $parts, $duration)) {
            throw new DomainException('Este grupo ya fue revisado y eliminado.');
        }

        $sanctioned = [];
        $skipped = 0;
        if ($decision !== 'clean') {
            foreach (self::staff($review) as $s) {
                $target = User::findForAdmin((int) $s['id']);
                if ($target === null || !Moderation::canActOnUser($actor, $target)) {
                    $skipped++;
                    continue;
                }
                try {
                    match ($decision) {
                        'restrict' => Moderation::restrictUser($actor, $target, $hours, $note, $parts),
                        'suspend'  => Moderation::suspendUser($actor, $target, $days > 0 ? $days : null, $note),
                        'delete'   => AccountDeletionService::requestByStaff($actor, $target, $note),
                    };
                    if ($decision === 'restrict') {
                        Moderation::warnUser($actor, $target, $note, 'group', $groupId);
                    }
                    $sanctioned[] = ['id' => (int) $target['id'], 'username' => (string) $target['username'], 'role' => (string) $s['role']];
                } catch (DomainException) {
                    $skipped++;
                }
            }
            GroupDeletion::setSanctioned($id, $sanctioned);
        }

        // Por si alguien llegó a entrar justo al cerrarse el grupo.
        Database::connection()->prepare('UPDATE conversation_participants SET left_at = NOW() WHERE conversation_id = ? AND left_at IS NULL')->execute([$groupId]);
        Group::deleteIfEmpty($groupId);

        if ($decision === 'clean' && !empty($review['requested_by'])) {
            Notification::notifySystem((int) $review['requested_by'], 'group_deleted', $groupId, ['name' => $title, 'action' => 'deleted']);
        }
        AuditLog::record((int) $actor['id'], 'group.delete', 'group', $groupId, array_filter([
            'name'       => $title,
            'decision'   => $decision,
            'category'   => $category,
            'note'       => $reason,
            'parts'      => $parts,
            'hours'      => $duration,
            'sanctioned' => array_column($sanctioned, 'username'),
        ]));
        return ['sanctioned' => count($sanctioned), 'skipped' => $skipped];
    }
}
