<?php
declare(strict_types=1);

namespace Trevix\Services;

use RuntimeException;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Models\Community;
use Trevix\Models\Notification;
use Trevix\Models\Post;
use Trevix\Models\RateLimit;
use Trevix\Models\User;

/** Crear comunidades, unirse, salir, moderar miembros y administrarlas (compartido por la web y la API). */
final class CommunityService
{
    /** Permisos de quien mira sobre la comunidad (según la membresía cargada con Community::find). */
    public static function access(array $community): array
    {
        $membership = is_array($community['membership'] ?? null) ? $community['membership'] : [];
        $active = ($membership['status'] ?? '') === 'active';
        $role = $active ? ($membership['role'] ?? null) : null;
        return [
            'member'  => $active,
            'owner'   => $role === 'owner',
            'manager' => in_array($role, ['owner', 'moderator'], true),
            'banned'  => ($membership['status'] ?? '') === 'banned',
            'pending' => ($membership['status'] ?? '') === 'pending',
            'canView' => $community['visibility'] === 'public' || $active,
            'canPost' => $active,
        ];
    }

    /** Los moderadores no pueden quitar publicaciones del administrador. */
    public static function canModeratePost(array $community, array $access, int $authorId): bool
    {
        return $access['manager'] && ($access['owner'] || $authorId !== $community['owner_id']);
    }

    /** @return array{id:int, slug:string} */
    public static function create(
        array $user,
        string $name,
        string $description,
        string $category,
        string $visibility,
        string $kind = 'club',
        ?string $location = null,
        ?string $locationCity = null,
        ?string $locationRegion = null,
        ?float $locationLat = null,
        ?float $locationLng = null,
    ): array {
        $uid = (int) $user['id'];
        Guard::verifiedEmail($user);
        Guard::assertAllowed($user, 'communities');

        $name = self::singleLine($name);
        $description = Guard::cleanText($description);
        $visibility = $visibility !== '' ? $visibility : 'public';
        $kind = isset(Community::KINDS[$kind]) ? $kind : 'club';
        $errors = self::validateInfo($name, $description, $category);
        if (!isset(Community::VISIBILITIES[$visibility])) {
            $errors['visibility'] = 'Elige si la comunidad será pública o privada.';
        }
        $location = $location !== null ? self::singleLine($location) : null;
        $locationCity = $locationCity !== null ? self::singleLine($locationCity) : null;
        $locationRegion = $locationRegion !== null ? self::singleLine($locationRegion) : null;
        if ($location !== null && mb_strlen($location) > 120) {
            $errors['location'] = 'La ubicación no puede superar 120 caracteres.';
        }
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }

        $rateKey = 'user:' . $uid;
        if (RateLimit::tooManyAttempts('community_create', $rateKey)) {
            $seconds = RateLimit::availableIn('community_create', $rateKey);
            $message = t('Creaste varias comunidades hoy. Podrás crear otra en {n} h.', ['n' => max(1, (int) ceil($seconds / 3600))]);
            throw new ActionError($message, 429, ['name' => $message], max(1, $seconds));
        }
        RateLimit::hit('community_create', $rateKey);

        $created = Community::create(
            $uid,
            $name,
            $description !== '' ? $description : null,
            $category,
            $visibility,
            $kind,
            $location !== '' ? $location : null,
            $locationCity !== '' ? $locationCity : null,
            $locationRegion !== '' ? $locationRegion : null,
            $locationLat,
            $locationLng,
        );
        return ['id' => (int) $created['id'], 'slug' => (string) $created['slug']];
    }

    /** Límite de acciones por persona y comunidad activa con la membresía de quien actúa. */
    public static function load(int $uid, int $communityId): array
    {
        Guard::rateLimit('community_action', 'user:' . $uid, 'Vas demasiado rápido. Espera un momento.');
        RateLimit::hit('community_action', 'user:' . $uid);
        $community = $communityId > 0 ? Community::find($communityId, $uid) : null;
        if ($community === null) {
            throw new ActionError('Esta comunidad ya no está disponible.', 404);
        }
        return $community;
    }

    public static function join(int $uid, array $community): string
    {
        $user = User::findActiveById($uid);
        if ($user !== null) {
            Guard::assertAllowed($user, 'communities');
        }
        $state = $community['membership']['status'] ?? null;
        if ($state === 'banned') {
            throw new ActionError('No puedes unirte a esta comunidad.', 403);
        }
        $invite = $state === null ? Community::invite((int) $community['id'], $uid) : null;
        $direct = $invite !== null && in_array($invite['inviter_role'], ['owner', 'moderator'], true);
        $result = $state === null ? Community::join($community['id'], $uid, $community['visibility'] === 'private' && !$direct) : null;
        if ($result !== null) {
            Community::clearInvite((int) $community['id'], $uid);
        }
        if ($result === 'pending') {
            foreach (Community::managerIds($community['id']) as $managerId) {
                Notification::notify($managerId, $uid, 'community_request', null, null, $community['id']);
            }
        } elseif ($result === 'active') {
            foreach (Community::managerIds((int) $community['id']) as $managerId) {
                Notification::notifyCommunityActivity($managerId, $uid, 'community_joined', (int) $community['id'], null, null, 3);
            }
        }
        return ($result ?? $state) === 'pending'
            ? 'Enviaste tu solicitud. Te avisaremos cuando la acepten.'
            : t('Ahora eres miembro de {name}.', ['name' => $community['name']]);
    }

    public const MAX_INVITES = 20;

    /** Personas a las que un miembro puede invitar. */
    public static function inviteCandidates(int $uid, array $community, string $term): array
    {
        self::requireRole(self::access($community)['member']);
        return Community::inviteCandidates((int) $community['id'], $uid, $term);
    }

    /** Envía hasta 20 invitaciones a amigos o seguidores. Devuelve cuántas se enviaron. */
    public static function invite(int $uid, array $community, array $userIds): int
    {
        self::requireRole(self::access($community)['member']);
        $user = User::findActiveById($uid);
        if ($user !== null) {
            Guard::assertAllowed($user, 'communities');
        }
        $ids = array_values(array_unique(array_filter(array_map('intval', array_filter($userIds, 'is_scalar')), static fn (int $id) => $id > 0 && $id !== $uid)));
        if ($ids === []) {
            throw ActionError::field('user_ids', 'Elige al menos a una persona.');
        }
        if (count($ids) > self::MAX_INVITES) {
            throw ActionError::field('user_ids', t('Puedes invitar hasta {n} personas a la vez.', ['n' => self::MAX_INVITES]));
        }
        if (Community::invitesSentToday($uid) + count($ids) > 100) {
            throw new ActionError('Enviaste muchas invitaciones hoy. Inténtalo mañana.', 429);
        }
        $communityId = (int) $community['id'];
        $sent = 0;
        foreach (Community::inviteCandidates($communityId, $uid, '', $ids, self::MAX_INVITES) as $row) {
            $target = (int) $row['id'];
            if ((int) $row['invited'] === 1 || !Community::addInvite($communityId, $target, $uid)) {
                continue;
            }
            Notification::notify($target, $uid, 'community_invite', null, null, $communityId);
            $sent++;
        }
        return $sent;
    }

    public static function leave(int $uid, array $community): string
    {
        if (($community['membership']['role'] ?? '') === 'owner') {
            throw new ActionError('Eres el administrador: transfiere la comunidad a otro miembro antes de salir.');
        }
        $previous = Community::leave($community['id'], $uid);
        if ($previous === 'pending') {
            Notification::removeForCommunity($community['id'], $uid, 'community_request');
        }
        return $previous === 'pending' ? 'Cancelaste tu solicitud.' : t('Saliste de {name}.', ['name' => $community['name']]);
    }

    public static function resolveRequest(int $uid, array $community, int $targetId, bool $approve): string
    {
        self::requireRole(self::access($community)['manager']);
        $done = $approve ? Community::approve($community['id'], $targetId) : Community::reject($community['id'], $targetId);
        if (!$done) {
            throw new ActionError('Esa solicitud ya no está pendiente.', 409);
        }
        Notification::removeForCommunity($community['id'], $targetId, 'community_request');
        if ($approve) {
            Notification::notify($targetId, $uid, 'community_accepted', null, null, $community['id']);
        }
        return $approve ? 'Aceptaste la solicitud.' : 'Rechazaste la solicitud.';
    }

    public static function ban(int $uid, array $community, int $targetId): string
    {
        $access = self::access($community);
        self::requireRole($access['manager']);
        $target = Community::membership($community['id'], $targetId);
        if ($targetId === $uid || $target === null || $target['role'] === 'owner') {
            throw new ActionError('No puedes vetar a esta persona.', 403);
        }
        if ($target['role'] === 'moderator' && !$access['owner']) {
            throw new ActionError('Solo el administrador puede vetar a un moderador.', 403);
        }
        if (!Community::ban($community['id'], $targetId)) {
            throw new ActionError('Esa persona ya estaba vetada.', 409);
        }
        if ($target['status'] === 'pending') {
            Notification::removeForCommunity($community['id'], $targetId, 'community_request');
        }
        Notification::deleteFromCommunity($targetId, (int) $community['id']);
        Notification::notifySystem($targetId, 'community_banned', (int) $community['id'], ['name' => $community['name']], (int) $community['id']);
        return 'La persona fue vetada y ya no puede participar en la comunidad.';
    }

    public static function unban(array $community, int $targetId): string
    {
        self::requireRole(self::access($community)['manager']);
        if (!Community::unban($community['id'], $targetId)) {
            throw new ActionError('Esa persona no estaba vetada.', 409);
        }
        Notification::notifySystem($targetId, 'community_unbanned', (int) $community['id'], ['name' => $community['name']], (int) $community['id']);
        return 'Levantaste el veto. Esa persona puede volver a unirse.';
    }

    public static function setRole(array $community, int $targetId, bool $promote): string
    {
        self::requireRole(self::access($community)['owner']);
        if (!Community::setRole($community['id'], $targetId, $promote ? 'moderator' : 'member')) {
            throw new ActionError('Solo se puede cambiar el rol de miembros activos.', 409);
        }
        if (Notification::notify($targetId, (int) $community['owner_id'], 'community_role', null, null, (int) $community['id'])) {
            Notification::setMeta($targetId, 'community_role', ['on' => $promote], (int) $community['id']);
        }
        return $promote ? 'Nombraste a un nuevo moderador.' : 'Esa persona ya no es moderadora.';
    }

    public static function removePost(array $community, int $postId): string
    {
        $access = self::access($community);
        self::requireRole($access['manager']);
        $post = $postId > 0 ? Post::findRaw($postId) : null;
        if ($post === null || (int) $post['community_id'] !== $community['id']) {
            throw new ActionError('Esa publicación ya no está en la comunidad.', 404);
        }
        if (!self::canModeratePost($community, $access, (int) $post['user_id'])) {
            throw new ActionError('No puedes quitar esta publicación.', 403);
        }
        if (Community::removePost($community, (int) $post['id'])) {
            Notification::removeCommunityPost((int) $post['id']);
            Notification::notifySystem((int) $post['user_id'], 'community_post_removed', (int) $post['id'],
                ['name' => $community['name'], 'body' => mb_strimwidth(trim((string) ($post['body'] ?? '')), 0, 120, '…')], (int) $community['id']);
        }
        return 'Quitaste la publicación de la comunidad.';
    }

    /**
     * Datos, imágenes ($_FILES['avatar'] y $_FILES['cover']) y visibilidad (solo el administrador).
     *
     * @param array{name:string, description:string, category:string, visibility:string} $info
     */
    public static function update(int $uid, array $community, array $info, bool $removeAvatar, bool $removeCover): string
    {
        self::requireRole(self::access($community)['owner']);
        $name = self::singleLine((string) $info['name']);
        $description = Guard::cleanText((string) $info['description']);
        $category = (string) $info['category'];
        $visibility = (string) $info['visibility'];

        $errors = self::validateInfo($name, $description, $category);
        if (!isset(Community::VISIBILITIES[$visibility])) {
            $errors['visibility'] = 'Elige si la comunidad será pública o privada.';
        }
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }

        $images = [];
        foreach (['avatar', 'cover'] as $kind) {
            try {
                $images[$kind] = ImageUpload::storeProfileImage($kind, 'community_' . $kind);
            } catch (RuntimeException $e) {
                foreach ($images as $path) {
                    ImageUpload::delete($path);
                }
                throw ActionError::field($kind, $e->getMessage());
            }
        }

        Community::update($community['id'], $name, $description !== '' ? $description : null, $category);
        $remove = ['avatar' => $removeAvatar, 'cover' => $removeCover];
        foreach (['avatar', 'cover'] as $kind) {
            if ($images[$kind] !== null) {
                Community::setImage($community, $kind, $images[$kind]);
            } elseif ($remove[$kind]) {
                Community::setImage($community, $kind, null);
            }
        }

        if ($visibility === $community['visibility']) {
            return 'Guardaste los cambios de la comunidad.';
        }
        $accepted = Community::setVisibility($community['id'], $visibility);
        foreach ($accepted as $acceptedId) {
            Notification::removeForCommunity($community['id'], $acceptedId, 'community_request');
            Notification::notify($acceptedId, $uid, 'community_accepted', null, null, $community['id']);
        }
        return $visibility === 'public'
            ? ($accepted !== [] ? t('La comunidad ahora es pública y se aceptaron {n} solicitudes pendientes.', ['n' => count($accepted)]) : 'La comunidad ahora es pública.')
            : 'La comunidad ahora es privada: solo sus miembros verán las publicaciones.';
    }

    /** Pasa la administración a otro miembro activo. Devuelve la cuenta que la recibe. */
    public static function transfer(array $user, array $community, string $username, string $password, string $usernameField, string $passwordField): array
    {
        self::requireRole(self::access($community)['owner']);
        SettingsService::confirmPassword($user, $password, $passwordField);

        $username = ltrim(mb_strtolower(trim($username)), '@');
        $target = $username !== '' ? User::findByUsername($username) : null;
        $membership = $target !== null ? Community::membership($community['id'], (int) $target['id']) : null;
        if ($target === null || $target['status'] !== 'active' || ($membership['status'] ?? '') !== 'active' || (int) $target['id'] === (int) $user['id']) {
            throw ActionError::field($usernameField, 'Escribe el usuario de un miembro activo de la comunidad.');
        }
        if (!Community::transfer($community['id'], (int) $user['id'], (int) $target['id'])) {
            throw ActionError::field($usernameField, 'No se pudo transferir la comunidad a esa persona.', 409);
        }
        return $target;
    }

    public static function delete(array $user, array $community, string $confirm, string $password, string $confirmField, string $passwordField): void
    {
        self::requireRole(self::access($community)['owner']);
        if (!hash_equals($community['slug'], trim($confirm))) {
            throw ActionError::field($confirmField, t('Escribe exactamente «{slug}» para confirmar.', ['slug' => $community['slug']]));
        }
        SettingsService::confirmPassword($user, $password, $passwordField);
        Community::delete($community);
    }

    public static function validateInfo(string $name, string $description, string $category): array
    {
        $limits = Config::get('app.limits');
        $errors = [];
        $length = mb_strlen($name);
        if ($length < 3 || $length > (int) $limits['community_name']) {
            $errors['name'] = t('El nombre debe tener entre 3 y {n} caracteres.', ['n' => (int) $limits['community_name']]);
        } elseif (!preg_match('/[\p{L}\p{N}]/u', $name)) {
            $errors['name'] = 'El nombre debe incluir letras o números.';
        }
        if (mb_strlen($description) > (int) $limits['community_description']) {
            $errors['description'] = t('La descripción no puede superar los {n} caracteres.', ['n' => (int) $limits['community_description']]);
        }
        if (!in_array($category, Community::CATEGORIES, true)) {
            $errors['category'] = 'Elige una categoría de la lista.';
        }
        return $errors;
    }

    /**
     * Guarda ajustes estilo Facebook Groups (solo owner/mod).
     *
     * @param array<string, mixed> $input
     */
    public static function saveSettings(array $community, array $input): string
    {
        self::requireRole(self::access($community)['manager']);
        $current = is_array($community['settings'] ?? null) ? $community['settings'] : Community::defaultSettings();
        $incoming = is_array($input['settings'] ?? null) ? $input['settings'] : [];
        $settings = self::normalizeSettings($current, $incoming);
        $fields = ['settings' => $settings];
        if (array_key_exists('color', $input)) {
            $color = trim((string) $input['color']);
            $fields['color'] = $color !== '' && preg_match('/^#[0-9A-Fa-f]{6}$/', $color) ? $color : null;
        }
        if (array_key_exists('location', $input)) {
            $loc = Guard::singleLine((string) $input['location'], 120);
            $fields['location'] = $loc;
        }
        if (array_key_exists('welcome_message', $input)) {
            $welcome = Guard::cleanText((string) $input['welcome_message']);
            $fields['welcome_message'] = mb_substr($welcome, 0, 2000) ?: null;
        }
        if (array_key_exists('hidden', $input)) {
            $fields['hidden'] = filter_var($input['hidden'], FILTER_VALIDATE_BOOLEAN);
        }
        Community::updateSettings((int) $community['id'], $fields);
        return 'Guardaste la configuración de la comunidad.';
    }

    /**
     * Fusiona solo claves conocidas y tipa bool/texto para que el JSON se conserve bien en longtext.
     *
     * @param array<string, mixed> $current
     * @param array<string, mixed> $incoming
     * @return array<string, mixed>
     */
    private static function normalizeSettings(array $current, array $incoming): array
    {
        $defaults = Community::defaultSettings();
        $out = array_replace_recursive($defaults, $current);
        $stringKeys = ['who_can_post', 'who_can_create_chats', 'sort_comments', 'sort_posts', 'default_tab', 'who_can_join', 'who_can_approve'];
        $boolKeys = ['approve_edits', 'post_approval', 'anonymous'];
        $allowedWho = ['members', 'admins'];
        foreach ($stringKeys as $key) {
            if (!array_key_exists($key, $incoming)) {
                continue;
            }
            $value = trim((string) $incoming[$key]);
            if (in_array($key, ['who_can_post', 'who_can_create_chats', 'who_can_approve'], true)) {
                $out[$key] = in_array($value, $allowedWho, true) ? $value : ($out[$key] ?? $defaults[$key]);
            } elseif ($value !== '') {
                $out[$key] = mb_substr($value, 0, 40);
            }
        }
        foreach ($boolKeys as $key) {
            if (array_key_exists($key, $incoming)) {
                $out[$key] = filter_var($incoming[$key], FILTER_VALIDATE_BOOLEAN);
            }
        }
        if (isset($incoming['formats']) && is_array($incoming['formats'])) {
            $formats = is_array($out['formats'] ?? null) ? $out['formats'] : $defaults['formats'];
            foreach (['files', 'polls', 'events', 'gif'] as $fmt) {
                if (array_key_exists($fmt, $incoming['formats'])) {
                    $formats[$fmt] = filter_var($incoming['formats'][$fmt], FILTER_VALIDATE_BOOLEAN);
                }
            }
            $out['formats'] = $formats;
        }
        return $out;
    }

    /** @return list<array{id:int,title:string,body:string,position:int}> */
    public static function rules(array $community): array
    {
        return Community::rules((int) $community['id']);
    }

    public static function addRule(array $community, string $title, string $body): array
    {
        self::requireRole(self::access($community)['manager']);
        $title = mb_substr(trim($title), 0, 50);
        $body = mb_substr(Guard::cleanText($body), 0, 500);
        if ($title === '' || mb_strlen($title) < 3) {
            throw ActionError::field('title', 'Escribe un resumen de la regla (mínimo 3 caracteres).');
        }
        if ($body === '') {
            throw ActionError::field('body', 'Escribe los detalles de la regla.');
        }
        $id = Community::addRule((int) $community['id'], $title, $body);
        return ['id' => $id, 'title' => $title, 'body' => $body];
    }

    public static function updateRule(array $community, int $ruleId, string $title, string $body): void
    {
        self::requireRole(self::access($community)['manager']);
        $title = mb_substr(trim($title), 0, 50);
        $body = mb_substr(Guard::cleanText($body), 0, 500);
        if ($title === '' || $body === '') {
            throw new ActionError('Completa el título y los detalles de la regla.');
        }
        if (!Community::updateRule((int) $community['id'], $ruleId, $title, $body)) {
            throw new ActionError('Esa regla ya no existe.', 404);
        }
    }

    public static function deleteRule(array $community, int $ruleId): void
    {
        self::requireRole(self::access($community)['manager']);
        if (!Community::deleteRule((int) $community['id'], $ruleId)) {
            throw new ActionError('Esa regla ya no existe.', 404);
        }
    }

    private static function singleLine(string $text): string
    {
        return trim((string) preg_replace('/\s+/u', ' ', Guard::cleanText($text)));
    }

    private static function requireRole(bool $allowed): void
    {
        if (!$allowed) {
            throw new ActionError('No tienes permiso para hacer esto en la comunidad.', 403);
        }
    }
}
