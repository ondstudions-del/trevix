<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Core\ActionError;
use Trevix\Core\Request;
use Trevix\Models\Follow;
use Trevix\Models\Group;
use Trevix\Models\Notification;
use Trevix\Models\NotificationCatalog;
use Trevix\Models\NotificationMute;
use Trevix\Models\ProfileAlert;
use Trevix\Services\CommentService;
use Trevix\Services\CommunityService;
use Trevix\Services\GroupService;
use Trevix\Services\PostService;
use Trevix\Services\RelationshipService;

/** Avisos de actividad. Las solicitudes de seguimiento van aparte, en /me/follow-requests. */
final class NotificationController extends ApiController
{
    /** GET /notifications?filter=all|mentions&before= */
    public function index(): never
    {
        $uid = $this->uid();
        $filter = Request::queryIn('filter', NotificationCatalog::FILTERS, 'all');
        $list = Notification::listFor(
            $uid,
            NotificationCatalog::filter($filter),
            max(0, (int) Request::query('before')) ?: null,
            $this->limit('notifications_page', 30)
        );

        $followerIds = [];
        foreach ($list['items'] as $item) {
            if (in_array($item['type'], ['follow', 'follow_accepted', 'suggest_user'], true) && $item['actor'] !== null) {
                $followerIds[] = $item['actor']['id'];
            }
        }
        $relations = Follow::relationsFor($uid, $followerIds);
        foreach ($list['items'] as &$item) {
            if (in_array($item['type'], ['follow', 'follow_accepted', 'suggest_user'], true) && $item['actor'] !== null) {
                $item['actor']['relation'] = $relations[$item['actor']['id']];
            }
        }
        unset($item);

        Reply::ok(array_map([Present::class, 'notification'], $list['items']), [
            'next'   => $list['nextBefore'] !== null ? ['before' => $list['nextBefore']] : null,
            'counts' => Present::counts($this->user()),
        ]);
    }

    /** POST /notifications/read-all */
    public function readAll(): never
    {
        Reply::ok(['marked' => Notification::markAllRead($this->uid())]);
    }

    /** POST /notifications/{id}/read — devuelve a dónde lleva el aviso. */
    public function read(string $id): never
    {
        $uid = $this->uid();
        $notification = Notification::findFor($uid, (int) $id);
        if ($notification === null) {
            $this->notFound('Esa notificación ya no está disponible.');
        }
        Notification::markRead($uid, (int) $id);
        $type = (string) ($notification['type'] ?? '');
        $photoKind = null;
        if (in_array($type, ['profile_photo_like', 'profile_photo_comment'], true)) {
            $photoKind = ((int) ($notification['ref_id'] ?? 0) === 2) ? 'cover' : 'avatar';
        }
        Reply::ok([
            'id'     => (int) $notification['id'],
            'target' => [
                'post_id'        => $notification['post_id'] !== null ? (int) $notification['post_id'] : null,
                'comment_id'     => $notification['comment_id'] !== null ? (int) $notification['comment_id'] : null,
                'community_slug' => $notification['community_slug'],
                'username'       => $photoKind !== null
                    ? ($notification['owner_username'] ?? null)
                    : $notification['username'],
                'photo_kind'     => $photoKind,
                'ref_id'         => $notification['ref_id'] !== null ? (int) $notification['ref_id'] : null,
                'group_invite_code' => $notification['group_invite_code'] ?? null,
                'entity_kind'    => $notification['ev_entity_type'] ?? null,
                'entity_id'      => !empty($notification['ev_entity_id']) ? (int) $notification['ev_entity_id'] : null,
                'entity_slug'    => $notification['ev_community_slug'] ?? null,
            ],
        ]);
    }

    /** DELETE /notifications/{id} */
    public function destroy(string $id): never
    {
        $uid = $this->uid();
        if (!Notification::deleteOne($uid, (int) $id)) {
            $this->notFound('Esa notificación ya no está disponible.');
        }
        Reply::ok(['deleted' => true, 'counts' => Present::counts($this->user())]);
    }

    /** POST /notifications/{id}/not-interested — oculta el post del feed y borra el aviso. */
    public function notInterested(string $id): never
    {
        $uid = $this->uid();
        $row = Notification::rowFor($uid, (int) $id);
        if ($row === null) {
            $this->notFound('Esa notificación ya no está disponible.');
        }
        $this->dismiss($uid, $row);
        Reply::ok(['deleted' => true, 'counts' => $this->counts()]);
    }

    private function dismiss(int $uid, array $row): void
    {
        $postId = (int) ($row['post_id'] ?? 0);
        switch ($row['type']) {
            case 'suggest_user':
                NotificationMute::add($uid, 'dismiss_user', (int) $row['actor_id']);
                break;
            case 'suggest_community':
                NotificationMute::add($uid, 'dismiss_comm', (int) $row['community_id']);
                break;
            case 'suggest_group':
                NotificationMute::add($uid, 'dismiss_group', (int) $row['ref_id']);
                break;
            default:
                if ($postId < 1) {
                    throw new ActionError('Esta notificación no está ligada a una publicación.', 422);
                }
                PostService::notInterested($uid, $postId, true);
        }
        Notification::deleteOne($uid, (int) $row['id']);
    }

    private function counts(): array
    {
        $user = $this->user();
        $user['unread_notifications'] = Notification::unreadCount((int) $user['id']);
        return Present::counts($user);
    }

    /**
     * POST /notifications/{id}/action {action, body?, actor_id?} — acción rápida desde el aviso del teléfono o la bandeja.
     * Con id 0 se responde a una solicitud de seguimiento (actor_id de quien la envió).
     */
    public function action(string $id): never
    {
        $uid = $this->uid();
        $action = Input::str('action');
        if ((int) $id === 0 && in_array($action, ['accept', 'reject'], true)) {
            $result = RelationshipService::follow($uid, Input::int('actor_id'), $action);
            Reply::ok(['message' => $result['message'], 'counts' => $this->counts()]);
        }
        $row = Notification::rowFor($uid, (int) $id);
        if ($row === null) {
            $this->notFound('Esa notificación ya no está disponible.');
        }
        $type = (string) $row['type'];
        $actor = (int) ($row['actor_id'] ?? 0);
        $post = (int) ($row['post_id'] ?? 0);
        $comment = (int) ($row['comment_id'] ?? 0);
        $community = (int) ($row['community_id'] ?? 0);
        $ref = (int) ($row['ref_id'] ?? 0);
        $message = null;

        switch ($action) {
            case 'read':
                break;
            case 'like':
                PostService::interact('like', $uid, $post, true);
                break;
            case 'comment_like':
                CommentService::react($uid, $comment, 'like');
                break;
            case 'comment_reply':
                if ($comment < 1) {
                    throw new ActionError('Este comentario ya no está disponible.', 404);
                }
                CommentService::create($this->user(), $post, Input::str('body', false), $comment);
                $message = 'Respuesta enviada.';
                break;
            case 'follow':
                if (!in_array($type, ['follow', 'suggest_user', 'follow_accepted'], true)) {
                    throw new ActionError('Acción no válida.', 400);
                }
                $message = RelationshipService::follow($uid, $actor, 'follow')['message'];
                break;
            case 'join':
                if ($type === 'suggest_group') {
                    $group = Group::find($ref) ?? throw new ActionError('Este grupo ya no está disponible.', 404);
                    if (($group['visibility'] ?? '') !== 'public') {
                        throw new ActionError('Este grupo ya no está disponible.', 404);
                    }
                    $message = GroupService::join($this->user(), (string) $group['invite_code'])['message'];
                } elseif (in_array($type, ['suggest_community', 'community_invite'], true)) {
                    $message = CommunityService::join($uid, CommunityService::load($uid, $community));
                } else {
                    throw new ActionError('Acción no válida.', 400);
                }
                break;
            case 'accept':
            case 'reject':
                $approve = $action === 'accept';
                if ($type === 'community_request') {
                    $message = CommunityService::resolveRequest($uid, CommunityService::load($uid, $community), $actor, $approve);
                } elseif ($type === 'group_request') {
                    $message = GroupService::resolveRequest($uid, GroupService::load($uid, $ref), $actor, $approve);
                } else {
                    throw new ActionError('Acción no válida.', 400);
                }
                Reply::ok(['message' => $message, 'removed' => true, 'counts' => $this->counts()]);
            case 'not_interested':
                $this->dismiss($uid, $row);
                Reply::ok(['message' => 'No volveremos a mostrarte esto.', 'removed' => true, 'counts' => $this->counts()]);
            default:
                throw new ActionError('Acción no válida.', 400);
        }
        Notification::markRead($uid, (int) $row['id']);
        Reply::ok(['message' => $message, 'removed' => false, 'counts' => $this->counts()]);
    }

    /** GET /notifications/mutes */
    public function mutes(): never
    {
        Reply::ok(array_map(static fn (array $m): array => [
            'kind' => $m['kind'], 'ref_id' => $m['ref_id'], 'name' => $m['name'], 'avatar_url' => Present::file($m['avatar']),
        ], NotificationMute::listFor($this->uid())));
    }

    /** DELETE /notifications/mutes/{type}/{id} */
    public function unmute(string $kind, string $ref): never
    {
        NotificationMute::remove($this->uid(), $kind, (int) $ref);
        Reply::ok(['removed' => true]);
    }

    /** POST /notifications/{id}/mute — apaga la campana del actor y borra sus avisos. */
    public function mute(string $id): never
    {
        $uid = $this->uid();
        $row = Notification::rowFor($uid, (int) $id);
        if ($row === null) {
            $this->notFound('Esa notificación ya no está disponible.');
        }
        $actorId = (int) ($row['actor_id'] ?? 0);
        if ($actorId < 1) {
            throw new ActionError('No se puede silenciar este aviso.', 422);
        }
        $type = (string) $row['type'];
        $community = (int) ($row['community_id'] ?? 0);
        if ($community > 0 && str_starts_with($type, 'community')) {
            NotificationMute::add($uid, 'community', $community);
            $removed = Notification::deleteFromCommunity($uid, $community);
            Reply::ok(['removed' => $removed, 'kind' => 'community', 'counts' => $this->counts(), 'message' => 'Desactivaste los avisos de esta comunidad.']);
        }
        if ($type !== 'suggest_group' && in_array($type, NotificationCatalog::GROUPS, true)) {
            NotificationMute::add($uid, 'group', (int) $row['ref_id']);
            $removed = Notification::deleteFromGroup($uid, (int) $row['ref_id']);
            Reply::ok(['removed' => $removed, 'kind' => 'group', 'counts' => $this->counts(), 'message' => 'Desactivaste los avisos de este grupo.']);
        }
        if (in_array($type, ['suggest_community', 'suggest_group'], true)) {
            $this->dismiss($uid, $row);
            Reply::ok(['removed' => 1, 'kind' => 'suggestion', 'counts' => $this->counts(), 'message' => 'No volveremos a mostrarte esto.']);
        }
        ProfileAlert::set($uid, $actorId, false);
        NotificationMute::add($uid, 'user', $actorId);
        $removed = Notification::deleteFromActor($uid, $actorId);
        Reply::ok([
            'removed' => $removed,
            'kind'    => 'user',
            'counts'  => $this->counts(),
            'message' => 'Desactivaste los avisos de esta persona.',
        ]);
    }
}
