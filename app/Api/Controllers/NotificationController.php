<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Core\ActionError;
use Trevix\Core\Request;
use Trevix\Models\Follow;
use Trevix\Models\Notification;
use Trevix\Models\ProfileAlert;
use Trevix\Services\PostService;

/** Avisos de actividad. Las solicitudes de seguimiento van aparte, en /me/follow-requests. */
final class NotificationController extends ApiController
{
    /** GET /notifications?filter=all|mentions&before= */
    public function index(): never
    {
        $uid = $this->uid();
        $filter = Request::queryIn('filter', ['all', 'mentions'], 'all');
        $list = Notification::listFor(
            $uid,
            $filter === 'mentions' ? Notification::MENTION_TYPES : null,
            max(0, (int) Request::query('before')) ?: null,
            $this->limit('notifications_page', 30)
        );

        $followerIds = [];
        foreach ($list['items'] as $item) {
            if ($item['type'] === 'follow' && $item['actor'] !== null) {
                $followerIds[] = $item['actor']['id'];
            }
        }
        $relations = Follow::relationsFor($uid, $followerIds);
        foreach ($list['items'] as &$item) {
            if ($item['type'] === 'follow' && $item['actor'] !== null) {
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
        $postId = (int) ($row['post_id'] ?? 0);
        if ($postId < 1) {
            throw new ActionError('Esta notificación no está ligada a una publicación.', 422);
        }
        PostService::notInterested($uid, $postId, true);
        Notification::deleteOne($uid, (int) $id);
        Reply::ok(['deleted' => true, 'counts' => Present::counts($this->user())]);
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
        ProfileAlert::set($uid, $actorId, false);
        $removed = Notification::deleteFromActor($uid, $actorId);
        Reply::ok([
            'removed' => $removed,
            'counts'  => Present::counts($this->user()),
            'message' => 'Desactivaste los avisos de esta persona.',
        ]);
    }
}
