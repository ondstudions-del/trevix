<?php
declare(strict_types=1);

namespace Trevix\Services;

use DateTimeImmutable;
use Throwable;
use Trevix\Core\ActionError;
use Trevix\Core\Deferred;
use Trevix\Models\Community;
use Trevix\Models\Post;
use Trevix\Models\User;

/** Publicaciones programadas: se guardan en el servidor y salen solas a la hora elegida. */
final class ScheduledPostService
{
    public const MIN_MINUTES = 5;
    public const MAX_DAYS = 90;
    public const MAX_PENDING = 30;

    private const STAMP = '/storage/cache/scheduled-posts.stamp';
    private const FALLBACK_EVERY = 60;

    private static bool $checked = false;

    /** Fecha ISO 8601 (con zona) o marca de tiempo Unix → DATETIME del servidor. */
    public static function parse(string $value): string
    {
        $value = trim($value);
        $time = null;
        if (ctype_digit($value)) {
            $time = (int) $value;
        } elseif ($value !== '' && preg_match('/^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}/', $value)) {
            try {
                $time = (new DateTimeImmutable($value))->getTimestamp();
            } catch (Throwable) {
                $time = null;
            }
        }
        if ($time === null || $time <= 0) {
            throw ActionError::field('scheduled_at', 'Elige una fecha y hora válidas.');
        }
        $now = time();
        // Un minuto de margen por lo que tarda la subida.
        if ($time < $now + (self::MIN_MINUTES - 1) * 60) {
            throw ActionError::field('scheduled_at', 'Programa la publicación para dentro de al menos 5 minutos.');
        }
        if ($time > $now + self::MAX_DAYS * 86400 + 60) {
            throw ActionError::field('scheduled_at', 'Solo puedes programar publicaciones hasta 90 días antes.');
        }
        return date('Y-m-d H:i:s', $time);
    }

    public static function assertRoom(int $uid): void
    {
        if (Post::scheduledCount($uid) >= self::MAX_PENDING) {
            throw ActionError::field('scheduled_at', 'Ya tienes 30 publicaciones programadas. Publica o elimina alguna.');
        }
    }

    /** Respaldo del cron: al cargar el feed, como mucho una vez por minuto. */
    public static function later(): void
    {
        if (self::$checked || PHP_SAPI === 'cli') {
            return;
        }
        self::$checked = true;
        $stamp = BASE_PATH . self::STAMP;
        $last = is_file($stamp) ? (int) @filemtime($stamp) : 0;
        if (time() - $last < self::FALLBACK_EVERY || !@touch($stamp)) {
            return;
        }
        Deferred::run(static fn () => self::run(10));
    }

    /** Publica las vencidas. Devuelve cuántas salieron. */
    public static function run(int $limit = 25): int
    {
        $done = 0;
        foreach (Post::dueScheduled($limit) as $id) {
            try {
                if (self::publish($id, true) !== null) {
                    $done++;
                }
            } catch (ActionError $e) {
                Post::failScheduled($id, $e->getMessage());
            } catch (Throwable $e) {
                error_log('[ScheduledPost] ' . $id . ': ' . $e->getMessage());
            }
        }
        return $done;
    }

    public static function reschedule(int $uid, int $id, string $value): void
    {
        self::own($uid, $id);
        Post::reschedule($id, self::parse($value));
    }

    public static function publishNow(int $uid, int $id): int
    {
        self::own($uid, $id);
        $newId = self::publish($id, false);
        if ($newId === null) {
            throw new ActionError('Esta publicación programada ya no existe.', 404);
        }
        return $newId;
    }

    public static function delete(int $uid, int $id): void
    {
        Post::delete(self::own($uid, $id));
    }

    private static function own(int $uid, int $id): array
    {
        $row = $id > 0 ? Post::findScheduled($id) : null;
        if ($row === null || (int) $row['user_id'] !== $uid) {
            throw new ActionError('Esta publicación programada ya no existe.', 404);
        }
        return $row;
    }

    private static function publish(int $id, bool $onlyDue): ?int
    {
        $row = Post::findScheduled($id);
        if ($row === null) {
            return null;
        }
        $uid = (int) $row['user_id'];
        $user = User::findForSession($uid);
        if ($user === null) {
            throw new ActionError('Tu cuenta no puede publicar ahora.', 403);
        }
        Guard::verifiedEmail($user);
        Guard::assertAllowed($user, 'posts');
        if ($row['format'] === 'thread' && User::isCreator($user)) {
            throw new ActionError('Las cuentas de creador de contenido no publican hilos.', 403);
        }
        $communityId = !empty($row['community_id']) ? (int) $row['community_id'] : null;
        if ($communityId !== null) {
            $community = Community::find($communityId, $uid);
            if ($community === null || ($community['membership']['status'] ?? '') !== 'active') {
                throw new ActionError('Para publicar en esta comunidad tienes que ser miembro.', 403);
            }
            $settings = is_array($community['settings'] ?? null) ? $community['settings'] : Community::defaultSettings();
            $role = (string) ($community['membership']['role'] ?? 'member');
            if (($settings['who_can_post'] ?? 'members') === 'admins' && !in_array($role, ['owner', 'moderator'], true)) {
                throw new ActionError('Solo los administradores pueden publicar en esta comunidad.', 403);
            }
        }
        if ($row['visibility'] === 'subscribers') {
            CollaboratorService::assertCanPublishExclusive($uid);
        }
        $sharedId = !empty($row['shared_post_id']) ? (int) $row['shared_post_id'] : null;
        if ($sharedId !== null && Post::findVisible($sharedId, $uid) === null) {
            throw new ActionError('La publicación que compartiste ya no está disponible.', 404);
        }

        $meta = json_decode((string) ($row['schedule_meta'] ?? ''), true) ?: [];
        $newId = Post::publishScheduled($id, $onlyDue);
        if ($newId === null) {
            return null;
        }
        $media = [];
        $original = !empty($meta['original_sound']);
        if ($original) {
            $media = array_map(static fn (array $m): array => $m + ['has_audio' => true], Post::mediaRows($newId));
        }
        try {
            PostService::afterPublish($uid, $newId, (string) ($row['body'] ?? ''), $media, $original, $sharedId, $communityId);
        } catch (Throwable $e) {
            error_log('[ScheduledPost] after ' . $newId . ': ' . $e->getMessage());
        }
        return $newId;
    }
}
