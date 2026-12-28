<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Models\Comment;
use Trevix\Models\Notification;
use Trevix\Models\Post;
use Trevix\Models\RateLimit;
use Trevix\Models\User;

/** Comentar y borrar comentarios (compartido por la web y la API). */
final class CommentService
{
    /**
     * El comentario lleva texto, un GIF o sticker de GIPHY ($gifId + $gifKind), o ambos.
     *
     * @return array{id:int, post_id:int, parent_id:?int, body:string, gif:?array, post_owner_id:int}
     */
    /** @param array{path:string,width:int,height:int}|null $media */
    public static function create(array $user, int $postId, string $body, int $parentParam = 0, string $gifId = '', string $gifKind = 'gif', ?array $media = null): array
    {
        $uid = (int) $user['id'];
        $post = $postId > 0 ? Post::findVisible($postId, $uid) : null;
        if ($post === null) {
            throw new ActionError('Esta publicación ya no está disponible.', 404);
        }
        Guard::verifiedEmail($user);
        Guard::assertAllowed($user, 'comments');

        $rateKey = 'user:' . $uid;
        Guard::rateLimit('comment_create', $rateKey, 'Comentaste muchas veces seguidas. Espera unos minutos.');

        $body = Guard::cleanText($body);
        $max = (int) Config::get('app.limits.comment_body');
        if ($body === '' && trim($gifId) === '' && $media === null) {
            throw ActionError::field('body', 'Escribe tu comentario, elige un sticker o adjunta una foto.');
        }
        if (mb_strlen($body) > $max) {
            throw ActionError::field('body', t('El comentario no puede superar los {n} caracteres.', ['n' => $max]));
        }
        if (trim($gifId) !== '' && $gifKind !== 'sticker') {
            throw ActionError::field('gif', 'En los comentarios solo puedes usar stickers.');
        }

        $parentId = null;
        $parent = null;
        if ($parentParam > 0) {
            $parent = Comment::find($parentParam);
            if ($parent === null || (int) $parent['post_id'] !== $postId) {
                throw new ActionError('El comentario al que respondes ya no existe.', 404);
            }
            // Un solo nivel de respuestas: responder a una respuesta cuelga del comentario principal.
            $parentId = $parent['parent_id'] !== null ? (int) $parent['parent_id'] : (int) $parent['id'];
        }

        $gif = Giphy::resolve($gifId, $gifKind);

        RateLimit::hit('comment_create', $rateKey);
        $id = Comment::create($postId, $uid, $parentId, $body, $gif, $media);
        self::notify($uid, $post, $id, $parent, $body);
        InterestService::fromPost($uid, $postId, InterestService::COMMENT);
        return [
            'id' => $id, 'post_id' => $postId, 'parent_id' => $parentId, 'body' => $body,
            'gif' => $gif !== null ? Giphy::fromRow($gif) : null,
            'media' => $media,
            'post_owner_id' => (int) $post['user']['id'],
        ];
    }

    /**
     * Me gusta o no me gusta en un comentario de una publicación visible; $reaction null lo quita.
     * Al dar me gusta se avisa al autor del comentario (como los me gusta de publicaciones).
     * @return array{reaction: ?string, likes: int, dislikes: int}
     */
    public static function react(int $uid, int $commentId, ?string $reaction): array
    {
        if ($reaction !== null && !isset(Comment::REACTIONS[$reaction])) {
            throw ActionError::field('value', 'Elige me gusta o no me gusta.');
        }
        $rateKey = 'user:' . $uid;
        Guard::rateLimit('interaction', $rateKey, 'Vas demasiado rápido. Espera un momento.');
        $comment = $commentId > 0 ? Comment::find($commentId) : null;
        if ($comment === null || Post::findVisible((int) $comment['post_id'], $uid) === null) {
            throw new ActionError('Este comentario ya no está disponible.', 404);
        }
        RateLimit::hit('interaction', $rateKey);
        $result = Comment::react($commentId, $uid, $reaction);
        $authorId = (int) $comment['user_id'];
        $postId = (int) $comment['post_id'];
        if ($reaction === 'like') {
            Notification::notify($authorId, $uid, 'comment_like', $postId, $commentId);
        } else {
            Notification::remove($authorId, $uid, 'comment_like', $postId, $commentId);
        }
        return $result;
    }

    /**
     * Edita el texto de un comentario propio (sin límite de tiempo). Conserva media/GIF/regalo.
     * @return array{comment: array, post_owner_id: int}
     */
    public static function edit(int $uid, int $commentId, string $body): array
    {
        $comment = $commentId > 0 ? Comment::find($commentId) : null;
        $post = $comment !== null ? Post::findRaw((int) $comment['post_id']) : null;
        if ($comment === null || $post === null || (int) $comment['user_id'] !== $uid) {
            throw new ActionError('No puedes editar este comentario.', 403);
        }
        $body = Guard::cleanText($body);
        $max = (int) Config::get('app.limits.comment_body');
        if (mb_strlen($body) > $max) {
            throw ActionError::field('body', t('El comentario no puede superar los {n} caracteres.', ['n' => $max]));
        }
        $hasMedia = !empty($comment['media_path']) || !empty($comment['gif_id']) || !empty($comment['gift_send_id']);
        if ($body === '' && !$hasMedia) {
            throw ActionError::field('body', 'Escribe tu comentario.');
        }
        if (!Comment::editBody($commentId, $uid, $body)) {
            throw new ActionError('No puedes editar este comentario.', 403);
        }
        $shaped = Comment::findShaped($commentId, $uid);
        if ($shaped === null) {
            throw new ActionError('No se pudo cargar el comentario.', 500);
        }
        return ['comment' => $shaped, 'post_owner_id' => (int) $post['user_id']];
    }

    /** Puede borrar el autor del comentario o el autor de la publicación. Devuelve el id de la publicación. */
    public static function delete(int $uid, int $commentId): int
    {
        $comment = $commentId > 0 ? Comment::find($commentId) : null;
        $post = $comment !== null ? Post::findRaw((int) $comment['post_id']) : null;
        if ($comment === null || $post === null || ((int) $comment['user_id'] !== $uid && (int) $post['user_id'] !== $uid)) {
            throw new ActionError('No puedes eliminar este comentario.', 403);
        }
        Comment::delete($comment);
        return (int) $post['id'];
    }

    /**
     * Respuesta: avisa a quien escribió el comentario respondido. El autor de la publicación recibe
     * "comentó" salvo que ya lo avisara la respuesta. Los mencionados restantes reciben la mención.
     */
    private static function notify(int $uid, array $post, int $commentId, ?array $parent, string $body): void
    {
        $postId = (int) $post['id'];
        $notified = [];
        if ($parent !== null && Notification::notify((int) $parent['user_id'], $uid, 'reply', $postId, $commentId)) {
            $notified[] = (int) $parent['user_id'];
        }
        $rootId = 0;
        if ($parent !== null && $parent['parent_id'] !== null) {
            $root = Comment::find((int) $parent['parent_id']);
            $rootId = $root !== null ? (int) $root['user_id'] : 0;
            if ($rootId > 0 && !in_array($rootId, $notified, true) && Post::findVisible($postId, $rootId) !== null
                && Notification::notify($rootId, $uid, 'thread_reply', $postId, $commentId)) {
                $notified[] = $rootId;
            }
        }
        $ownerId = (int) $post['user']['id'];
        if (!in_array($ownerId, $notified, true) && ($parent === null || (int) $parent['user_id'] !== $ownerId)
            && Notification::notify($ownerId, $uid, 'comment', $postId, $commentId)) {
            $notified[] = $ownerId;
        }
        Notification::notifyMentions($uid, $body, $postId, $commentId, $notified);

        $communityId = (int) ($post['community']['id'] ?? 0);
        if ($communityId > 0) {
            $mentioned = array_flip(Mentions::extract($body));
            foreach (Notification::communityParticipants($postId, $communityId, $uid) as $memberId) {
                if ($memberId === $ownerId || $memberId === $rootId || in_array($memberId, $notified, true)
                    || ($parent !== null && $memberId === (int) $parent['user_id'])) {
                    continue;
                }
                if ($mentioned !== []) {
                    $member = User::findActiveById($memberId);
                    if ($member !== null && isset($mentioned[mb_strtolower((string) $member['username'])])) {
                        continue;
                    }
                }
                Notification::notifyCommunityActivity($memberId, $uid, 'community_comment', $communityId, $postId, $commentId, 2);
            }
        }
    }
}
