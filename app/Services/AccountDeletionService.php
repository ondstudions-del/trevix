<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use PDOException;
use Throwable;
use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Core\Database;
use Trevix\Core\Password;
use Trevix\Core\Request;
use Trevix\Models\AccountDeletion;
use Trevix\Models\ApiToken;
use Trevix\Models\AuditLog;
use Trevix\Models\Community;
use Trevix\Models\Conversation;
use Trevix\Models\Event;
use Trevix\Models\Follow;
use Trevix\Models\Message;
use Trevix\Models\Post;
use Trevix\Models\RateLimit;
use Trevix\Models\Report;
use Trevix\Models\Song;
use Trevix\Models\Story;
use Trevix\Models\User;
use Trevix\Models\Wallet;
use Trevix\Models\Warning;

/**
 * Eliminación de cuentas en dos fases. Al pedirla (la persona, el equipo o el sistema) la cuenta queda oculta y sin
 * sesiones durante GRACE_DAYS; en ese plazo el equipo puede revisarla con un código de verificador, ponerle una
 * retención legal (orden judicial) o restaurarla, y la persona puede recuperarla o apelar. Al vencer se borra todo.
 */
final class AccountDeletionService
{
    public const GRACE_DAYS = 30;
    /** Validez de un código de verificador sin usar. */
    public const CODE_HOURS = 24;
    /** Tiempo que el verificador puede revisar la cuenta tras canjear el código. */
    public const REVIEW_HOURS = 2;
    private const PURGE_EVERY_SECONDS = 1800;

    /** La persona elimina su cuenta desde Ajustes (mismas comprobaciones que antes). */
    public static function requestBySelf(array $user, string $password, string $confirm, string $passwordField, string $confirmField): string
    {
        if (Auth::hasRole('admin', $user)) {
            throw new ActionError('Las cuentas de administración no se pueden desactivar ni eliminar desde aquí.', 403);
        }
        SettingsService::confirmPassword($user, $password, $passwordField);
        if (!hash_equals((string) $user['username'], mb_strtolower(trim($confirm)))) {
            throw ActionError::field($confirmField, 'Escribe tu nombre de usuario exactamente para confirmar.');
        }
        $id = (int) $user['id'];
        if (!AccountDeletion::schedule($id, 'self', null, null, self::GRACE_DAYS)) {
            throw new ActionError('No se pudo programar la eliminación de tu cuenta.', 409);
        }
        ApiToken::revokeAllFor($id);
        $date = self::purgeDate($id);
        AccountMail::securityNotice((string) $user['email'], (string) $user['display_name'], t(
            'Pediste eliminar tu cuenta. Quedó oculta y se borrará por completo el {date}. Hasta entonces puedes recuperarla iniciando sesión.',
            ['date' => $date]
        ));
        return t('Tu cuenta se eliminará por completo el {date}. Si cambias de opinión, inicia sesión antes de esa fecha para recuperarla.', ['date' => $date]);
    }

    /** Un moderador o administrador elimina una cuenta: también espera GRACE_DAYS antes del borrado definitivo. */
    public static function requestByStaff(array $actor, array $target, string $reason): string
    {
        if (!Moderation::canActOnUser($actor, $target)) {
            throw new DomainException('No tienes permiso para actuar sobre esta cuenta.');
        }
        $reason = trim($reason);
        if (mb_strlen($reason) < 5) {
            throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
        }
        $id = (int) $target['id'];
        if ($target['status'] === 'pending_deletion') {
            throw new DomainException('Esta cuenta ya está en fase de eliminación.');
        }
        if (!AccountDeletion::schedule($id, 'staff', (int) $actor['id'], $reason, self::GRACE_DAYS)) {
            throw new DomainException('No se pudo programar la eliminación de esta cuenta.');
        }
        ApiToken::revokeAllFor($id);
        $date = self::purgeDate($id);
        $closed = Report::close('user', $id, 'resolved', (int) $actor['id'], $reason);
        AuditLog::record((int) $actor['id'], 'user.delete_schedule', 'user', $id, array_filter([
            'username' => $target['username'], 'note' => $reason, 'purge_at' => $date, 'reports' => $closed,
        ]));
        AccountMail::securityNotice((string) $target['email'], (string) $target['display_name'], t(
            'El equipo de TREVIX eliminó tu cuenta. Motivo: {reason}. Se borrará por completo el {date}. Si crees que es un error, puedes apelar desde la pantalla de inicio de sesión antes de esa fecha.',
            ['reason' => $reason, 'date' => $date]
        ));
        return t('La cuenta de @{username} entró en fase de eliminación. Se borrará por completo el {date}.', ['username' => $target['username'], 'date' => $date]);
    }

    /** El equipo cancela la eliminación (también al aceptar una apelación). */
    public static function restoreByStaff(array $actor, array $target, ?string $note): string
    {
        if (!Moderation::canActOnUser($actor, $target)) {
            throw new DomainException('No tienes permiso para actuar sobre esta cuenta.');
        }
        if (!AccountDeletion::cancel((int) $target['id'])) {
            throw new DomainException('Esta cuenta no está en fase de eliminación.');
        }
        AuditLog::record((int) $actor['id'], 'user.delete_cancel', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'note' => $note,
        ]));
        AccountMail::securityNotice((string) $target['email'], (string) $target['display_name'],
            t('El equipo de TREVIX canceló la eliminación de tu cuenta. Ya puedes volver a iniciar sesión.'));
        return t('Restauramos la cuenta de @{username}.', ['username' => $target['username']]);
    }

    /**
     * La persona recupera la cuenta que ella misma eliminó (sin retención legal), con su usuario y contraseña.
     * Si la eliminó el equipo o tiene retención legal, tiene que apelar.
     */
    public static function restoreBySelf(string $identifier, string $password): void
    {
        $identifier = mb_strtolower(trim($identifier));
        if ($identifier === '' || $password === '') {
            throw ActionError::field('form', 'Escribe tu correo o usuario y tu contraseña.');
        }
        $ip = Request::ip();
        $key = $ip . '|' . $identifier;
        if (RateLimit::tooManyAttempts('login', $key) || RateLimit::tooManyAttempts('login_ip', $ip)) {
            $wait = max(RateLimit::availableIn('login', $key), RateLimit::availableIn('login_ip', $ip));
            $text = t('Demasiados intentos. Inténtalo de nuevo en {n} min.', ['n' => max(1, (int) ceil($wait / 60))]);
            throw new ActionError($text, 429, ['form' => $text], max(1, $wait));
        }
        $user = mb_strlen($identifier) <= 190 ? User::findForLogin($identifier) : null;
        if (!Password::verify($password, $user['password_hash'] ?? null)) {
            RateLimit::hit('login', $key);
            RateLimit::hit('login_ip', $ip);
            throw new ActionError('El correo, usuario o contraseña no son correctos.', 401, ['form' => 'El correo, usuario o contraseña no son correctos.']);
        }
        RateLimit::clear('login', $key);
        $row = AccountDeletion::find((int) $user['id']);
        if ($row === null || $row['status'] !== 'pending_deletion') {
            throw new ActionError('Tu cuenta no está en fase de eliminación: ya puedes iniciar sesión.', 409);
        }
        if (!self::canSelfRestore($row)) {
            throw new ActionError('El equipo de TREVIX tiene que revisar esta cuenta. Envía una apelación para recuperarla.', 403, ['appeal' => '1']);
        }
        AccountDeletion::cancel((int) $row['id']);
    }

    public static function canSelfRestore(array $row): bool
    {
        return ($row['deletion_source'] ?? null) === 'self' && empty($row['legal_hold_at']);
    }

    /** Datos para el inicio de sesión de una cuenta en fase de eliminación. */
    public static function loginBlock(int $userId): ActionError
    {
        $row = AccountDeletion::find($userId) ?? [];
        $date = !empty($row['deletion_purge_at']) ? full_date((string) $row['deletion_purge_at']) : '';
        $self = self::canSelfRestore($row);
        $message = $self
            ? t('Pediste eliminar esta cuenta. Se borrará por completo el {date}. Puedes recuperarla ahora.', ['date' => $date])
            : t('Esta cuenta está en fase de eliminación y se borrará el {date}. Si crees que es un error, puedes apelar.', ['date' => $date]);
        if (!$self && !empty($row['deletion_reason'])) {
            $message .= ' ' . t('Motivo: {reason}', ['reason' => $row['deletion_reason']]);
        }
        return new ActionError($message, 403, [
            'form'             => $message,
            'pending_deletion' => '1',
            'can_restore'      => $self ? '1' : '0',
            'purge_at'         => (string) ($row['deletion_purge_at'] ?? ''),
        ]);
    }

    /** Retención legal (orden judicial u obligación legal): solo administradores. Mientras esté activa no se borra. */
    public static function setHold(array $actor, array $target, ?string $reason): string
    {
        if (!Auth::hasRole('admin', $actor)) {
            throw new DomainException('Esta acción es exclusiva de los administradores.');
        }
        if ($reason !== null && mb_strlen(trim($reason)) < 5) {
            throw new DomainException('Escribe el motivo de la retención (al menos 5 caracteres), por ejemplo el número de la orden.');
        }
        AccountDeletion::setHold((int) $target['id'], $reason !== null ? trim($reason) : null);
        AuditLog::record((int) $actor['id'], $reason !== null ? 'user.legal_hold' : 'user.legal_release', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'note' => $reason,
        ]));
        return $reason !== null
            ? t('Retención legal activada: la cuenta de @{username} no se borrará hasta que la quites.', ['username' => $target['username']])
            : t('Quitamos la retención legal de @{username}.', ['username' => $target['username']]);
    }

    /**
     * Genera un código de verificador para revisar una cuenta en fase de eliminación. Se muestra una sola vez;
     * se guarda solo su hash. Devuelve [código, caduca].
     *
     * @return array{code: string, expires_at: string}
     */
    public static function createCode(array $actor, array $target, ?string $purpose): array
    {
        if (!Auth::hasRole('moderator', $actor)) {
            throw new DomainException('Esta acción es exclusiva del equipo.');
        }
        if ($target['status'] !== 'pending_deletion') {
            throw new DomainException('Solo se pueden revisar las cuentas en fase de eliminación.');
        }
        $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
        $raw = '';
        for ($i = 0; $i < 12; $i++) {
            $raw .= $alphabet[random_int(0, strlen($alphabet) - 1)];
        }
        $code = implode('-', str_split($raw, 4));
        AccountDeletion::createCode((int) $target['id'], (int) $actor['id'], self::hashCode($code), $purpose, self::CODE_HOURS);
        AuditLog::record((int) $actor['id'], 'deletion.code', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'note' => $purpose,
        ]));
        return ['code' => $code, 'expires_at' => date('Y-m-d H:i:s', time() + self::CODE_HOURS * 3600)];
    }

    /** El verificador canjea el código: obtiene acceso de solo lectura a la cuenta durante REVIEW_HOURS. */
    public static function redeemCode(array $verifier, string $code): int
    {
        if (!Auth::hasRole('moderator', $verifier)) {
            throw new DomainException('Esta acción es exclusiva del equipo.');
        }
        $key = 'review|' . $verifier['id'];
        if (RateLimit::tooManyAttempts('password_confirm', $key)) {
            throw new ActionError('Demasiados intentos. Espera unos minutos.', 429);
        }
        $userId = AccountDeletion::redeemCode(self::hashCode($code), (int) $verifier['id']);
        if ($userId === null) {
            RateLimit::hit('password_confirm', $key);
            throw ActionError::field('code', 'Ese código no es válido, ya se usó o venció.');
        }
        RateLimit::clear('password_confirm', $key);
        $target = AccountDeletion::find($userId);
        AuditLog::record((int) $verifier['id'], 'deletion.review', 'user', $userId, array_filter([
            'username' => $target['username'] ?? null,
        ]));
        return $userId;
    }

    public static function canReview(array $verifier, int $userId): bool
    {
        return AccountDeletion::hasAccess((int) $verifier['id'], $userId, self::REVIEW_HOURS);
    }

    /** Contenido de la cuenta para el verificador (solo lectura). */
    public static function review(array $verifier, int $userId): array
    {
        if (!self::canReview($verifier, $userId)) {
            throw new ActionError('Necesitas un código de verificador vigente para revisar esta cuenta.', 403);
        }
        $user = AccountDeletion::find($userId) ?? throw new ActionError('Esta cuenta ya no existe.', 404);
        return [
            'user'        => $user,
            'counts'      => AccountDeletion::reviewCounts($userId),
            'posts'       => AccountDeletion::reviewPosts($userId),
            'groups'      => AccountDeletion::reviewGroups($userId),
            'communities' => AccountDeletion::reviewCommunities($userId),
            'messages'    => AccountDeletion::reviewMessages($userId),
            'warnings'    => Warning::forUser($userId, true),
            'reports'     => Report::openAgainstUser($userId),
            'access_log'  => AccountDeletion::accessLog($userId),
        ];
    }

    /**
     * Borra las cuentas vencidas como mucho cada PURGE_EVERY_SECONDS, después de enviar la respuesta
     * (no hay cron: se aprovecha una petición frecuente).
     */
    public static function purgeDueLater(): void
    {
        $stamp = sys_get_temp_dir() . '/trevix-deletion-purge.stamp';
        $last = @filemtime($stamp);
        if ($last !== false && time() - $last < self::PURGE_EVERY_SECONDS) {
            return;
        }
        @touch($stamp);
        register_shutdown_function(static function (): void {
            if (function_exists('litespeed_finish_request')) {
                litespeed_finish_request();
            } elseif (function_exists('fastcgi_finish_request')) {
                fastcgi_finish_request();
            }
            try {
                self::purgeDue(3);
            } catch (Throwable $e) {
                error_log('[trevix] purge deletions: ' . $e->getMessage());
            }
        });
    }

    /** @return int cuentas borradas */
    public static function purgeDue(int $limit): int
    {
        $done = 0;
        foreach (AccountDeletion::dueIds($limit) as $id) {
            try {
                self::purge($id);
                $done++;
            } catch (Throwable $e) {
                error_log('[trevix] purge user ' . $id . ': ' . $e->getMessage());
            }
        }
        return $done;
    }

    /** Borrado definitivo de la cuenta y de todo su contenido. */
    public static function purge(int $userId): void
    {
        $row = AccountDeletion::find($userId);
        if ($row === null || $row['status'] !== 'pending_deletion' || !empty($row['legal_hold_at'])) {
            return;
        }
        $account = User::findBasicById($userId);
        $reviews = AccountDeletion::reviewCount($userId);

        foreach (Community::ownedBy($userId) as $community) {
            Community::delete($community);
        }

        $mediaPaths = array_merge(Post::mediaPathsByUser($userId), Story::mediaPathsByUser($userId));
        $songFiles = Song::filesByArtist($userId);
        $eventCovers = Event::coverPathsByUser($userId);
        $proofs = Wallet::proofPathsByUser($userId);
        try {
            Database::transaction(static function () use ($userId, &$mediaPaths): void {
                Post::releaseCountersForUser($userId);
                Event::releaseCountersForUser($userId);
                Follow::releaseCountersForUser($userId);
                Community::releaseCountersForUser($userId);
                Story::releaseViewsForUser($userId);
                $mediaPaths = array_merge($mediaPaths, Message::deleteAllFrom($userId));
                User::deletePermanently($userId);
                Conversation::deleteOrphans();
            });
        } catch (PDOException $e) {
            error_log('[trevix] purge user ' . $userId . ' failed: ' . $e->getMessage());
            throw $e;
        }
        AccountDeletion::logPurge($row, $reviews);

        ImageUpload::delete($account['avatar_path'] ?? null);
        ImageUpload::delete($account['cover_path'] ?? null);
        array_walk($mediaPaths, static fn (string $path) => MediaUpload::delete($path));
        array_walk($songFiles['audio'], static fn (string $path) => AudioUpload::delete($path));
        array_walk($songFiles['covers'], static fn (string $path) => ImageUpload::delete($path));
        array_walk($eventCovers, static fn (string $path) => ImageUpload::delete($path));
        array_walk($proofs, static fn (string $path) => ImageUpload::deleteProof($path));
    }

    private static function purgeDate(int $userId): string
    {
        $row = AccountDeletion::find($userId);
        return !empty($row['deletion_purge_at']) ? full_date((string) $row['deletion_purge_at']) : '';
    }

    private static function hashCode(string $code): string
    {
        $clean = strtoupper((string) preg_replace('/[^A-Za-z0-9]/', '', $code));
        return hash('sha256', 'trevix-deletion|' . $clean);
    }
}
