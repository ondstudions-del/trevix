<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use PDOException;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Core\Password;
use Trevix\Models\ApiToken;
use Trevix\Models\AuditLog;
use Trevix\Models\Comment;
use Trevix\Models\Community;
use Trevix\Models\Message;
use Trevix\Models\Notification;
use Trevix\Models\Post;
use Trevix\Models\PushDevice;
use Trevix\Models\Report;
use Trevix\Models\Song;
use Trevix\Models\Story;
use Trevix\Models\User;
use Trevix\Models\Warning;

/**
 * Acciones de moderación y administración. Cada método comprueba los permisos de quien actúa, aplica el
 * cambio, cierra los reportes pendientes del objetivo y lo anota en la auditoría.
 *
 * Reglas:
 *  - Nadie actúa sobre sí mismo ni sobre su propio contenido desde el panel.
 *  - Sobre una cuenta solo actúa quien tiene un rango estrictamente mayor.
 *  - Los moderadores moderan contenido de usuarios y suspenden cuentas de usuario como máximo N días.
 *  - Los administradores además cambian roles y verificación, suspenden sin fecha y gestionan comunidades.
 *
 * Los errores se lanzan como DomainException con un mensaje listo para mostrar.
 */
final class Moderation
{
    private const RANK = ['user' => 1, 'moderator' => 2, 'admin' => 3];

    public static function rank(?string $role): int
    {
        return self::RANK[$role ?? 'user'] ?? 1;
    }

    public static function isAdmin(array $actor): bool
    {
        return ($actor['role'] ?? '') === 'admin';
    }

    /** $actor puede actuar sobre la cuenta $target. */
    public static function canActOnUser(array $actor, array $target): bool
    {
        return (int) $actor['id'] !== (int) $target['id'] && self::rank($actor['role'] ?? null) > self::rank($target['role'] ?? null);
    }

    /** $actor puede moderar contenido de $author (los administradores, el de cualquiera salvo el propio). */
    public static function canModerateContentOf(array $actor, array $author): bool
    {
        if ((int) $actor['id'] === (int) $author['id']) {
            return false;
        }
        return self::isAdmin($actor) || self::rank($actor['role'] ?? null) > self::rank($author['role'] ?? null);
    }

    public static function maxModeratorDays(): int
    {
        return (int) Config::get('app.limits.moderator_suspension_days', 30);
    }

    // -------------------------------------------------------------------------
    // Contenido
    // -------------------------------------------------------------------------

    /** @param array $target vista previa de Report::preview('post', id) */
    public static function hidePost(array $actor, array $target, ?string $note): void
    {
        self::guardContent($actor, $target);
        if (!Post::setModerationStatus($target['row'], 'hidden')) {
            throw new DomainException('La publicación ya no está publicada.');
        }
        self::finish($actor, 'post.hide', 'post', (int) $target['row']['id'], $note, self::author($target) + [
            'excerpt' => self::excerpt((string) ($target['excerpt'] ?? '')),
        ]);
    }

    public static function restorePost(array $actor, array $target, ?string $note): void
    {
        self::guardContent($actor, $target);
        if (!Post::setModerationStatus($target['row'], 'published')) {
            throw new DomainException('La publicación no estaba oculta.');
        }
        Notification::notifySystem((int) $target['author']['id'], 'content_restored', (int) $target['row']['id'], ['body' => self::excerpt((string) ($target['excerpt'] ?? ''))]);
        AuditLog::record((int) $actor['id'], 'post.restore', 'post', (int) $target['row']['id'], array_filter([
            'author' => $target['author']['username'], 'note' => $note,
        ]));
    }

    /**
     * Destaca una publicación pública (arriba del inicio y en Destacados de Explorar) o la quita de destacadas.
     * Es una decisión editorial: solo administradores, también sobre publicaciones propias.
     */
    public static function featurePost(array $actor, int $postId, bool $feature): void
    {
        self::requireAdmin($actor);
        $raw = Post::findRaw($postId);
        if ($raw === null || $raw['status'] !== 'published') {
            throw new DomainException('La publicación ya no está publicada.');
        }
        if ($feature) {
            $community = !empty($raw['community_id']) ? Community::findAny((int) $raw['community_id']) : null;
            if ($raw['visibility'] !== 'public' || ($community !== null && $community['visibility'] !== 'public')) {
                throw new DomainException('Solo se pueden destacar publicaciones públicas.');
            }
        }
        if (!Post::setFeatured($postId, $feature ? (int) $actor['id'] : null)) {
            throw new DomainException($feature ? 'La publicación ya estaba destacada.' : 'La publicación no estaba destacada.');
        }
        if ($feature) {
            Notification::notify((int) $raw['user_id'], (int) $actor['id'], 'featured', $postId);
        }
        AuditLog::record((int) $actor['id'], $feature ? 'post.feature' : 'post.unfeature', 'post', $postId, []);
    }

    public static function deletePost(array $actor, array $target, ?string $note): void
    {
        self::guardContent($actor, $target);
        Post::delete($target['row']);
        self::finish($actor, 'post.delete', 'post', (int) $target['row']['id'], $note, self::author($target) + [
            'excerpt' => self::excerpt($target['excerpt']),
        ]);
    }

    /**
     * Marca una publicación como +18 o contenido explícito (o lo quita).
     * @param 'adult'|'explicit'|null $label null = quitar
     */
    public static function setPostAdult(array $actor, array $target, ?string $label): void
    {
        self::guardContent($actor, $target);
        $on = $label === 'adult' || $label === 'explicit';
        if (!Post::setAdultFlag((int) $target['row']['id'], $on, $on ? (string) $label : 'adult')) {
            throw new DomainException($on ? 'No se pudo marcar la publicación.' : 'La publicación no tenía marca +18.');
        }
        self::finish(
            $actor,
            $on ? 'post.adult' : 'post.adult_clear',
            'post',
            (int) $target['row']['id'],
            null,
            self::author($target) + ['label' => $on ? $label : null]
        );
    }

    /**
     * Marca un perfil como +18 o contenido explícito (o lo quita).
     * @param 'adult'|'explicit'|null $label null = quitar
     */
    public static function setUserAdult(array $actor, array $target, ?string $label): void
    {
        self::guardUser($actor, $target);
        $on = $label === 'adult' || $label === 'explicit';
        if (!User::setAdultFlag((int) $target['id'], $on, $on ? (string) $label : 'adult')) {
            throw new DomainException($on ? 'No se pudo marcar el perfil.' : 'El perfil no tenía marca +18.');
        }
        AuditLog::record((int) $actor['id'], $on ? 'user.adult' : 'user.adult_clear', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'] ?? null,
            'label'    => $on ? $label : null,
        ]));
    }

    public static function deleteComment(array $actor, array $target, ?string $note): void
    {
        self::guardContent($actor, $target);
        if ($target['status'] !== 'published' || Comment::find((int) $target['row']['id']) === null) {
            throw new DomainException('El comentario ya no existe.');
        }
        Comment::delete($target['row']);
        self::finish($actor, 'comment.delete', 'comment', (int) $target['row']['id'], $note, self::author($target) + [
            'post_id' => $target['row']['post_id'], 'excerpt' => self::excerpt($target['excerpt']),
        ]);
    }

    /** @param int $messageId  $target = Report::preview('message', id) */
    public static function deleteMessage(array $actor, int $messageId, array $target, ?string $note): void
    {
        self::guardContent($actor, $target);
        if (!Message::deleteByModerator($messageId)) {
            throw new DomainException('El mensaje ya estaba eliminado.');
        }
        self::finish($actor, 'message.delete', 'message', $messageId, $note, self::author($target));
    }

    public static function deleteStory(array $actor, array $target, ?string $note): void
    {
        self::guardContent($actor, $target);
        if ($target['status'] !== 'published') {
            throw new DomainException('La historia ya caducó.');
        }
        Story::delete($target['row']);
        self::finish($actor, 'story.delete', 'story', (int) $target['row']['id'], $note, self::author($target));
    }

    // -------------------------------------------------------------------------
    // Música
    // -------------------------------------------------------------------------

    /** @param array $song Song::findRaw() */
    public static function approveSong(array $actor, array $song, ?string $note): void
    {
        self::guardSong($actor, $song);
        if (!Song::transition((int) $song['id'], ['pending'], 'published', (int) $actor['id'], $note)) {
            throw new DomainException('Esta canción ya no está en revisión.');
        }
        self::notifyArtist($song, 'song_approved');
        self::recordSong($actor, 'song.approve', $song, $note);
    }

    public static function rejectSong(array $actor, array $song, string $reason): void
    {
        self::guardSong($actor, $song);
        self::requireReason($reason);
        if (!Song::transition((int) $song['id'], ['pending'], 'rejected', (int) $actor['id'], $reason)) {
            throw new DomainException('Esta canción ya no está en revisión.');
        }
        self::notifyArtist($song, 'song_rejected');
        self::recordSong($actor, 'song.reject', $song, $reason);
    }

    /**
     * Oculta en la biblioteca sin quitar el audio en reels ya publicados.
     * Canción TREVIX del artista: motivo obligatorio y aviso; sonido de reel: sin notificación.
     */
    public static function removeSong(array $actor, array $song, string $reason): void
    {
        self::guardSong($actor, $song);
        $isLibrarySong = Song::isArtistLibrarySong($song);
        if ($isLibrarySong) {
            self::requireReason($reason);
        }
        if (!Song::hideFromLibrary((int) $song['id'], (int) $actor['id'], $reason !== '' ? $reason : null)) {
            throw new DomainException('Esta canción no está publicada en la biblioteca.');
        }
        if ($isLibrarySong) {
            self::notifyArtist($song, 'song_removed');
        }
        self::recordSong($actor, 'song.hide_library', $song, $reason !== '' ? $reason : null);
    }

    public static function restoreSong(array $actor, array $song, ?string $note): void
    {
        self::guardSong($actor, $song);
        if (!Song::restoreToLibrary((int) $song['id'], (int) $actor['id'], $note)) {
            throw new DomainException('Esta canción no estaba retirada de la biblioteca.');
        }
        if (Song::isArtistLibrarySong($song)) {
            self::notifyArtist($song, 'song_approved');
        }
        self::recordSong($actor, 'song.restore_library', $song, $note);
    }

    private static function guardSong(array $actor, array $song): void
    {
        if (!self::canModerateContentOf($actor, ['id' => (int) $song['artist_id'], 'role' => $song['artist_role'] ?? 'user'])) {
            throw new DomainException('No puedes revisar esta canción.');
        }
    }

    /** Las canciones de catálogos externos no tienen artista en TREVIX a quien avisar. */
    private static function notifyArtist(array $song, string $type): void
    {
        if (!empty($song['artist_id'])) {
            Notification::notifySong((int) $song['artist_id'], $type, (int) $song['id']);
        }
    }

    private static function recordSong(array $actor, string $action, array $song, ?string $note): void
    {
        AuditLog::record((int) $actor['id'], $action, 'song', (int) $song['id'], array_filter([
            'title' => $song['title'], 'artist' => $song['username'] ?? null, 'note' => $note,
        ]));
    }

    // -------------------------------------------------------------------------
    // Cuentas
    // -------------------------------------------------------------------------

    /** @param ?int $days null = sin fecha de fin (solo administradores) */
    public static function suspendUser(array $actor, array $target, ?int $days, string $reason): void
    {
        self::guardUser($actor, $target);
        if (!self::isAdmin($actor) && ($days === null || $days > self::maxModeratorDays())) {
            throw new DomainException(t('Los moderadores pueden suspender como máximo {n} días.', ['n' => self::maxModeratorDays()]));
        }
        if ($days !== null && ($days < 1 || $days > 3650)) {
            throw new DomainException('Elige una duración válida.');
        }
        self::requireReason($reason);
        $until = $days !== null ? date('Y-m-d H:i:s', time() + $days * 86400) : null;
        $devices = PushDevice::forUsers([(int) $target['id']]);
        if (!User::suspend((int) $target['id'], $until, $reason)) {
            throw new DomainException('No se pudo suspender esta cuenta.');
        }
        PushNotifier::accountBlocked((int) $target['id'], $devices, $until === null, $reason, $until);
        ApiToken::revokeAllFor((int) $target['id']);
        self::finish($actor, 'user.suspend', 'user', (int) $target['id'], $reason, [
            'username' => $target['username'], 'days' => $days, 'until' => $until,
        ]);
    }

    /**
     * Restricción parcial por horas/días: la cuenta sigue activa, pero no puede usar las partes elegidas.
     *
     * @param list<string> $parts claves de Guard::RESTRICT_PARTS
     */
    public static function restrictUser(array $actor, array $target, int $hours, string $reason, array $parts): void
    {
        self::guardUser($actor, $target);
        self::requireReason($reason);
        if ($hours < 1 || $hours > 24 * 365) {
            throw new DomainException('Elige una duración entre 1 hora y 365 días.');
        }
        if (($target['status'] ?? '') !== 'active') {
            throw new DomainException('Solo se pueden restringir cuentas activas.');
        }
        $clean = [];
        foreach ($parts as $p) {
            $p = (string) $p;
            if (isset(Guard::RESTRICT_PARTS[$p])) {
                $clean[] = $p;
            }
        }
        $clean = array_values(array_unique($clean));
        if ($clean === []) {
            throw new DomainException('Elige al menos una parte a restringir (mensajes, publicaciones, etc.).');
        }
        $until = date('Y-m-d H:i:s', time() + $hours * 3600);
        if (!User::restrict((int) $target['id'], $until, $reason, $clean)) {
            throw new DomainException('No se pudo restringir esta cuenta.');
        }
        self::finish($actor, 'user.restrict', 'user', (int) $target['id'], $reason, [
            'username' => $target['username'],
            'hours'    => $hours,
            'until'    => $until,
            'parts'    => $clean,
        ]);
    }

    public static function clearRestriction(array $actor, array $target, ?string $note): void
    {
        self::guardUser($actor, $target);
        if (!User::clearRestriction((int) $target['id'])) {
            throw new DomainException('Esta cuenta no tiene una restricción activa.');
        }
        self::finish($actor, 'user.unrestrict', 'user', (int) $target['id'], $note ?? '', [
            'username' => $target['username'],
        ]);
    }

    /** Baneo: suspensión sin fecha de fin (solo administradores). Se puede levantar o apelar como cualquier suspensión. */
    public static function banUser(array $actor, array $target, string $reason): void
    {
        self::requireAdmin($actor);
        self::guardUser($actor, $target);
        self::requireReason($reason);
        if ($target['status'] === 'suspended' && empty($target['suspended_until'])) {
            throw new DomainException('Esta cuenta ya está baneada.');
        }
        $devices = PushDevice::forUsers([(int) $target['id']]);
        if (!User::suspend((int) $target['id'], null, $reason)) {
            throw new DomainException('No se pudo banear esta cuenta.');
        }
        PushNotifier::accountBlocked((int) $target['id'], $devices, true, $reason, null);
        ApiToken::revokeAllFor((int) $target['id']);
        self::finish($actor, 'user.ban', 'user', (int) $target['id'], $reason, ['username' => $target['username']]);
    }

    /**
     * Cambia los datos de la cuenta desde el panel (solo administradores, sobre cuentas de rango menor):
     * nombre, usuario, correo (y si está confirmado), teléfono y contraseña. Una contraseña nueva cierra todas
     * las sesiones y tokens de la app. La persona recibe un aviso de seguridad en su correo anterior.
     * La auditoría guarda qué cambió, nunca la contraseña.
     *
     * @param array{display_name: string, username: string, email: string, phone: string, password: string, email_verified: bool} $input
     * @return list<string> etiquetas de los campos cambiados (vacía si no hubo cambios)
     * @throws ActionError con errores por campo
     */
    public static function updateAccount(array $actor, array $target, array $input): array
    {
        self::requireAdmin($actor);
        self::guardUser($actor, $target);
        $id = (int) $target['id'];

        $name = AccountRules::normalizeName($input['display_name']);
        $username = mb_strtolower(trim($input['username']));
        $email = mb_strtolower(trim($input['email']));
        $phone = AccountRules::normalizePhone($input['phone']);
        $password = $input['password'];
        $verified = $input['email_verified'];

        $changes = [];
        $errors = [];
        if ($name !== $target['display_name']) {
            $errors['display_name'] = AccountRules::displayName($name);
            $changes['display_name'] = $name;
        }
        if ($username !== $target['username']) {
            $errors['username'] = AccountRules::username($username)
                ?? (User::usernameExists($username, $id) ? 'Ese nombre de usuario ya está en uso.' : null);
            $changes['username'] = $username;
        }
        $emailChanged = $email !== mb_strtolower((string) $target['email']);
        if ($emailChanged) {
            $errors['email'] = AccountRules::email($email)
                ?? (User::emailExists($email, $id) ? 'Ya existe una cuenta con ese correo.' : null);
            $changes['email'] = $email;
        }
        if ($emailChanged || $verified !== !empty($target['email_verified_at'])) {
            $changes['email_verified_at'] = $verified ? date('Y-m-d H:i:s') : null;
        }
        if ($phone !== (string) ($target['phone'] ?? '')) {
            $errors['phone'] = AccountRules::phone($phone);
            $changes['phone'] = $phone !== '' ? $phone : null;
        }
        if ($password !== '') {
            $errors['password'] = Password::policyError($password);
        }
        $errors = array_filter($errors);
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }
        if ($changes === [] && $password === '') {
            return [];
        }

        try {
            User::adminUpdate($id, $changes);
        } catch (PDOException $e) {
            if ($e->getCode() !== '23000') {
                throw $e;
            }
            throw ActionError::field(isset($changes['email']) ? 'email' : 'username', 'Ese nombre de usuario o correo ya está en uso.');
        }
        if ($password !== '') {
            User::updatePasswordHash($id, Password::hash($password));
            ApiToken::revokeAllFor($id);
        }

        $labels = array_values(array_intersect_key([
            'display_name'      => 'nombre',
            'username'          => 'nombre de usuario',
            'email'             => 'correo',
            'email_verified_at' => 'confirmación del correo',
            'phone'             => 'teléfono',
        ], $changes));
        if ($password !== '') {
            $labels[] = 'contraseña';
        }

        AuditLog::record((int) $actor['id'], 'user.edit', 'user', $id, array_filter([
            'username' => $target['username'],
            'fields'   => implode(', ', $labels),
            'from'     => isset($changes['username']) ? '@' . $target['username'] : null,
            'to'       => isset($changes['username']) ? '@' . $username : null,
        ]));
        AccountMail::securityNotice((string) $target['email'], (string) ($changes['display_name'] ?? $target['display_name']),
            t('El equipo de TREVIX actualizó estos datos de tu cuenta: {fields}.', ['fields' => implode(', ', array_map('t', $labels))])
            . ($password !== '' ? ' ' . t('Se cerraron todas tus sesiones; entra con la nueva contraseña.') : ''));
        return $labels;
    }

    public static function unsuspendUser(array $actor, array $target, ?string $note): void
    {
        self::guardUser($actor, $target);
        if (!User::unsuspend((int) $target['id'])) {
            throw new DomainException('La cuenta no estaba suspendida.');
        }
        Notification::notifySystem((int) $target['id'], 'account_restored', (int) $target['id']);
        AuditLog::record((int) $actor['id'], 'user.unsuspend', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'note' => $note,
        ]));
    }

    /**
     * Advierte a una cuenta: la persona recibe un aviso con el motivo y, durante los próximos días, no puede pedir
     * el verificado. $targetType / $targetId: el contenido que la motivó, si lo hay.
     */
    public static function warnUser(array $actor, array $target, string $reason, ?string $targetType = null, ?int $targetId = null): int
    {
        self::guardUser($actor, $target);
        self::requireReason($reason);
        if ($target['status'] === 'deleted') {
            throw new DomainException('Esta cuenta ya no existe.');
        }
        $id = Warning::create((int) $target['id'], (int) $actor['id'], $reason, $targetType, $targetId);
        Notification::notifySystem((int) $target['id'], 'warning', $id);
        AuditLog::record((int) $actor['id'], 'user.warn', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'note' => $reason, 'about' => $targetType !== null && $targetType !== 'user' ? $targetType . ' #' . $targetId : null,
        ]));
        return $id;
    }

    /** Retira una advertencia (deja de contar para el verificado); queda en el historial como retirada. */
    public static function revokeWarning(array $actor, int $warningId, ?string $note): void
    {
        $warning = Warning::find($warningId) ?? throw new DomainException('Esta advertencia no existe.');
        $target = User::findForAdmin((int) $warning['user_id']) ?? throw new DomainException('Esta cuenta ya no existe.');
        self::guardUser($actor, $target);
        if (!Warning::revoke($warningId, (int) $actor['id'])) {
            throw new DomainException('Esta advertencia ya estaba retirada.');
        }
        Notification::notifySystem((int) $target['id'], 'warning_revoked', $warningId);
        AuditLog::record((int) $actor['id'], 'user.warning_revoke', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'warning' => $warningId, 'note' => $note,
        ]));
    }

    public static function setRole(array $actor, array $target, string $role): void
    {
        self::requireAdmin($actor);
        if ((int) $actor['id'] === (int) $target['id']) {
            throw new DomainException('No puedes cambiar tu propio rol.');
        }
        if (!isset(self::RANK[$role])) {
            throw new DomainException('Elige un rol válido.');
        }
        if ($target['role'] === $role) {
            throw new DomainException('La cuenta ya tiene ese rol.');
        }
        if ($target['role'] === 'admin' && User::activeAdminCount() <= 1) {
            throw new DomainException('Debe quedar al menos un administrador activo.');
        }
        User::setRole((int) $target['id'], $role);
        Notification::notifySystem((int) $target['id'], 'role_changed', (int) $target['id'], ['role' => $role]);
        AuditLog::record((int) $actor['id'], 'user.role', 'user', (int) $target['id'], [
            'username' => $target['username'], 'from' => $target['role'], 'to' => $role,
        ]);
    }

    public static function setVerified(array $actor, array $target, bool $verified): void
    {
        self::requireAdmin($actor);
        if ((bool) $target['is_verified'] === $verified) {
            throw new DomainException($verified ? 'La cuenta ya está verificada.' : 'La cuenta no está verificada.');
        }
        User::setVerified((int) $target['id'], $verified);
        Notification::notifySystem((int) $target['id'], $verified ? 'verified_granted' : 'verified_removed', (int) $target['id']);
        AuditLog::record((int) $actor['id'], $verified ? 'user.verify' : 'user.unverify', 'user', (int) $target['id'], [
            'username' => $target['username'],
        ]);
    }

    // -------------------------------------------------------------------------
    // Comunidades (solo administradores)
    // -------------------------------------------------------------------------

    public static function suspendCommunity(array $actor, array $community, string $reason): void
    {
        self::requireAdmin($actor);
        self::requireReason($reason);
        if (!Community::setModerationStatus((int) $community['id'], 'suspended')) {
            throw new DomainException('La comunidad ya estaba suspendida.');
        }
        self::notifyCommunity($community, 'suspend', $reason);
        self::finish($actor, 'community.suspend', 'community', (int) $community['id'], $reason, ['name' => $community['name']]);
    }

    public static function restoreCommunity(array $actor, array $community, ?string $note): void
    {
        self::requireAdmin($actor);
        if (!Community::setModerationStatus((int) $community['id'], 'active')) {
            throw new DomainException('La comunidad no estaba suspendida.');
        }
        self::notifyCommunity($community, 'restore', null);
        AuditLog::record((int) $actor['id'], 'community.restore', 'community', (int) $community['id'], array_filter([
            'name' => $community['name'], 'note' => $note,
        ]));
    }

    public static function deleteCommunity(array $actor, array $community, string $reason): void
    {
        self::requireAdmin($actor);
        self::requireReason($reason);
        $managers = Community::managerIds((int) $community['id']);
        Community::delete($community);
        self::notifyCommunity($community, 'delete', $reason, $managers);
        self::finish($actor, 'community.delete', 'community', (int) $community['id'], $reason, [
            'name' => $community['name'], 'slug' => $community['slug'], 'members' => (int) $community['members_count'],
        ]);
    }

    /** Avisa a quienes administran la comunidad de una medida del equipo. */
    private static function notifyCommunity(array $community, string $action, ?string $reason, ?array $managers = null): void
    {
        $id = (int) $community['id'];
        $managers ??= Community::managerIds($id);
        if (!empty($community['owner_id'])) {
            $managers[] = (int) $community['owner_id'];
        }
        $meta = array_filter([
            'action' => $action,
            'name'   => (string) $community['name'],
            'reason' => $reason,
            'slug'   => in_array($action, ['suspend', 'delete'], true) ? null : ($community['slug'] ?? null),
        ]);
        foreach (array_unique($managers) as $uid) {
            Notification::notifySystem((int) $uid, 'community_status', $id, $meta);
        }
    }

    public static function verifyCommunity(array $actor, array $community, bool $verified): void
    {
        self::requireAdmin($actor);
        if (!Community::setVerified((int) $community['id'], $verified)) {
            throw new DomainException('No se pudo actualizar la verificación.');
        }
        $pending = \Trevix\Models\EntityVerificationRequest::latest('community', (int) $community['id']);
        if ($pending !== null && ($pending['status'] ?? '') === 'pending') {
            \Trevix\Models\EntityVerificationRequest::decide(
                (int) $pending['id'],
                $verified ? 'approved' : 'rejected',
                (int) $actor['id'],
                $verified ? null : 'Quitada por el equipo'
            );
        }
        self::notifyCommunity($community, $verified ? 'verify' : 'unverify', null);
        AuditLog::record((int) $actor['id'], $verified ? 'community.verify' : 'community.unverify', 'community', (int) $community['id'], [
            'name' => $community['name'],
        ]);
    }

    /** Aviso del equipo a administradores y moderadores de la comunidad. */
    public static function warnCommunity(array $actor, array $community, string $message): void
    {
        self::requireAdmin($actor);
        self::requireReason($message);
        $alertId = Community::recordStaffAlert((int) $community['id'], (int) $actor['id'], $message);
        foreach (Community::managerIds((int) $community['id']) as $uid) {
            Notification::notifyCommunityStaffAlert($uid, (int) $actor['id'], (int) $community['id'], $alertId);
        }
        AuditLog::record((int) $actor['id'], 'community.warn', 'community', (int) $community['id'], [
            'name' => $community['name'], 'note' => $message, 'alert_id' => $alertId,
        ]);
    }

    // -------------------------------------------------------------------------
    // Reportes
    // -------------------------------------------------------------------------

    public static function takeReports(array $actor, string $type, int $targetId): void
    {
        if (Report::markReviewing($type, $targetId, (int) $actor['id']) === 0) {
            throw new DomainException('No hay reportes nuevos para tomar.');
        }
        AuditLog::record((int) $actor['id'], 'report.reviewing', $type, $targetId);
    }

    /** Cierra los reportes del objetivo sin aplicar ninguna medida (descartados o resueltos). */
    public static function closeReports(array $actor, string $type, int $targetId, string $status, ?string $note): void
    {
        $closed = Report::close($type, $targetId, $status, (int) $actor['id'], $note);
        if ($closed === 0) {
            throw new DomainException('Estos reportes ya estaban cerrados.');
        }
        AuditLog::record((int) $actor['id'], $status === 'dismissed' ? 'report.dismiss' : 'report.resolve', $type, $targetId, array_filter([
            'reports' => $closed, 'note' => $note,
        ]));
    }

    // -------------------------------------------------------------------------

    private static function guardContent(array $actor, array $target): void
    {
        if (!self::canModerateContentOf($actor, $target['author'])) {
            throw new DomainException('No tienes permiso para moderar este contenido.');
        }
    }

    private static function guardUser(array $actor, array $target): void
    {
        if (!self::canActOnUser($actor, $target)) {
            throw new DomainException('No tienes permiso para actuar sobre esta cuenta.');
        }
    }

    private static function requireAdmin(array $actor): void
    {
        if (!self::isAdmin($actor)) {
            throw new DomainException('Esta acción es exclusiva de los administradores.');
        }
    }

    private static function requireReason(string $reason): void
    {
        if (mb_strlen(trim($reason)) < 5) {
            throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
        }
    }

    /** Cierra como resueltos los reportes pendientes del objetivo y anota la acción. */
    private static function finish(array $actor, string $action, string $type, int $targetId, ?string $note, array $details): void
    {
        $closed = Report::close($type, $targetId, 'resolved', (int) $actor['id'], $note ?: (AuditLog::ACTIONS[$action] ?? null));
        AuditLog::record((int) $actor['id'], $action, $type, $targetId, array_filter($details + [
            'note' => $note, 'reports' => $closed,
        ], static fn ($v) => $v !== null && $v !== '' && $v !== 0));

        $author = (int) ($details['author_id'] ?? 0);
        $body = array_filter(['what' => $type, 'body' => (string) ($details['excerpt'] ?? '')]);
        if ($action === 'post.hide') {
            Notification::notifySystem($author, 'content_hidden', $targetId, $body);
        } elseif (in_array($action, ['post.delete', 'comment.delete', 'story.delete', 'message.delete'], true)) {
            Notification::notifySystem($author, 'content_removed', $targetId, $body);
        } elseif ($action === 'user.restrict') {
            Notification::notifySystem($targetId, 'account_restricted', $targetId, ['reason' => (string) $note, 'until' => (string) ($details['until'] ?? '')]);
        } elseif ($action === 'user.unrestrict') {
            Notification::notifySystem($targetId, 'account_unrestricted', $targetId);
        }
    }

    /** Autor del contenido moderado para la auditoría (el id permite contarle la falta aunque cambie de usuario). */
    private static function author(array $target): array
    {
        return ['author' => $target['author']['username'], 'author_id' => (int) $target['author']['id']];
    }

    private static function excerpt(string $text): string
    {
        return mb_strimwidth(trim($text), 0, 120, '…');
    }
}
