<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Api\Present;
use Trevix\Models\Conversation;
use Trevix\Models\Message;
use Trevix\Models\Notification;
use Trevix\Models\NotificationCatalog;
use Trevix\Models\Push;

/**
 * Lo nuevo para los avisos del teléfono desde unos cursores, listo para mostrar (título, texto, foto y pantalla).
 * Lo usan GET me/push (Android lo consulta al despertar) y el envío por Firebase a iPhone, para que ambos digan
 * exactamente lo mismo. Cursores: n último aviso, m último mensaje, f última solicitud de seguimiento y r fecha de la
 * última reacción revisada.
 */
final class PushFeed
{
    private const DATE = '/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/';

    public static function validDate(string $value): bool
    {
        return preg_match(self::DATE, $value) === 1;
    }

    /**
     * @param array{n:int, m:int, f:int, r:string} $cursor  r = fecha desde la que se buscan reacciones
     * @return array{items: list<array>, cursor: array{n:int, m:int, f:int, r:string}}
     */
    public static function collect(int $uid, array $cursor): array
    {
        $since = (string) $cursor['r'];
        $next = [
            'n' => max(0, (int) $cursor['n']),
            'm' => max(0, (int) $cursor['m']),
            'f' => max(0, (int) $cursor['f']),
            'r' => Push::until(),
        ];
        $items = [];

        foreach (Notification::unreadSince($uid, $next['n'], 20) as $n) {
            $next['n'] = max($next['n'], (int) $n['id']);
            $actor = $n['actor'] !== null ? Present::user($n['actor']) : null;
            $type = (string) $n['type'];
            $name = (string) ($actor['display_name'] ?? 'TREVIX');
            $action = self::sentence(t((string) $n['text']));
            $excerpt = $n['excerpt'] !== null && $n['excerpt'] !== '' ? ' «' . $n['excerpt'] . '»' : '';
            // Título = persona; texto = acción clara («te ha seguido.»). headline = una sola línea para alertas.
            if ($type === 'live_started' && empty($n['live_active'])) {
                continue;
            }
            $entity = $n['entity'] ?? null;
            $avatar = $actor !== null ? ($actor['avatar_url'] ?? null) : Present::file($entity['avatar'] ?? null);
            $image = empty($n['sensitive']) && $entity === null ? Present::file($n['thumb'] ?? null) : null;
            if ($image !== null && $image === $avatar) {
                $image = null;
            }
            $items[] = [
                'kind'       => 'activity',
                'key'        => 'n' . $n['id'],
                'id'         => (int) $n['id'],
                'type'       => $type,
                'title'      => $name,
                'text'       => $action . $excerpt,
                'headline'   => self::activityHeadline($type, $name, $action),
                'label'      => $n['label'],
                'group'      => $n['group'],
                'content'    => $n['content'],
                'avatar_url' => $avatar,
                'image_url'  => $image,
                'actions'    => self::actions($n['actions'], $type),
                'actor_id'   => $actor['id'] ?? null,
                'post_id'    => $n['post_id'],
                'ref_id'     => $n['ref_id'],
                'link'       => $n['link'],
                'at'         => Present::date($n['created_at']),
            ];
        }

        foreach (Push::followRequests($uid, $next['f'], 10) as $r) {
            $next['f'] = max($next['f'], (int) $r['id']);
            $user = Present::user(['id' => $r['user_id']] + $r);
            $name = (string) $user['display_name'];
            $items[] = [
                'kind'       => 'request',
                'key'        => 'f' . $r['id'],
                'id'         => (int) $r['id'],
                'type'       => 'follow_request',
                'title'      => $name,
                'text'       => t('Quiere seguirte.'),
                'headline'   => t('{name} quiere seguirte', ['name' => $name]),
                'label'      => NotificationCatalog::label('follow_request', null),
                'group'      => 'follows',
                'actions'    => self::actions(['accept', 'reject'], 'follow_request'),
                'actor_id'   => (int) $user['id'],
                'avatar_url' => $user['avatar_url'],
                'link'       => 'notifications.php?tab=requests',
                'at'         => null,
            ];
        }

        // «Entregado» (doble check) solo cuando llegan mensajes nuevos: evita escribir en cada consulta.
        $messages = Push::messages($uid, $next['m'], 30);
        if ($messages !== []) {
            Conversation::markDelivered($uid);
        }
        foreach ($messages as $m) {
            $next['m'] = max($next['m'], (int) $m['id']);
            $items[] = self::messageItem($m, $uid);
        }

        foreach (Push::reactions($uid, $since, $next['r'], 20) as $r) {
            if ($r['private_at'] !== null) {
                $items[] = self::privateItem('r' . $r['message_id'] . '-' . $r['user_id'], (string) $r['created_at']);
                continue;
            }
            $user = Present::user(['id' => $r['user_id']] + $r);
            $items[] = [
                'kind'            => 'reaction',
                'key'             => 'r' . $r['message_id'] . '-' . $r['user_id'],
                'id'              => (int) $r['message_id'],
                'conversation_id' => (int) $r['conversation_id'],
                'title'           => trim((string) ($r['nickname'] ?? '')) !== '' ? (string) $r['nickname'] : $user['display_name'],
                'text'            => t('Reaccionó {emoji} a tu mensaje: «{summary}»', [
                    'emoji'   => $r['emoji'],
                    'summary' => (self::sealed($r, $uid) !== null ? E2eeEscrow::summaryFor($uid, $r, $uid) : null) ?? Message::summary($r),
                ]),
                'emoji'           => $r['emoji'],
                'avatar_url'      => $user['avatar_url'],
                'link'            => 'messages.php?c=' . (int) $r['conversation_id'],
                'e2ee'            => self::sealed($r, $uid),
                'at'              => Present::date($r['created_at']),
            ];
        }

        return ['items' => $items, 'cursor' => $next];
    }

    /**
     * Mensajes desde $fromId (incluido) listos para mostrar, sin tocar cursores ni el «entregado». Van dentro del aviso
     * de Firebase a Android para mostrarlos sin esperar a GET me/push (que después no los repite: misma clave).
     *
     * @return list<array>
     */
    public static function messagesFrom(int $uid, int $fromId, int $limit = 4): array
    {
        return array_map(static fn (array $m): array => self::messageItem($m, $uid), Push::messages($uid, max(0, $fromId - 1), $limit));
    }

    /**
     * Aviso discreto de un chat privado: no dice quién escribió ni qué, no lleva foto ni «Responder» y abre la bandeja
     * (el chat se abre con el PIN). En iPhone todos se juntan en uno (apns-collapse-id «private»).
     */
    private static function privateItem(string $key, string $at): array
    {
        return [
            'kind'       => 'private',
            'key'        => $key,
            'title'      => 'TREVIX',
            'text'       => t('Tienes un mensaje nuevo.'),
            'avatar_url' => null,
            'link'       => 'messages.php',
            'at'         => Present::date($at),
        ];
    }

    private static function messageItem(array $m, int $uid): array
    {
        if ($m['private_at'] !== null) {
            return self::privateItem('m' . $m['id'], (string) $m['created_at']);
        }
        $user = Present::user(['id' => $m['user_id']] + $m);
        $group = $m['conversation_type'] === 'group';
        $sealed = self::sealed($m, (int) $m['sender_id']);
        $clear = $sealed !== null ? E2eeEscrow::summaryFor($uid, $m, (int) $m['sender_id']) : null;
        $reply = (int) ($m['reply_sender_id'] ?? 0) === $uid;
        $lead = $reply ? t('Te respondió') . ': ' : (!empty($m['forwarded']) ? t('Reenviado') . ': ' : '');
        $body = $clear ?? self::messageText($m);
        return [
            'kind'            => 'message',
            'key'             => 'm' . $m['id'],
            'id'              => (int) $m['id'],
            'conversation_id' => (int) $m['conversation_id'],
            'title'           => $group
                ? (string) $m['group_title']
                : (trim((string) ($m['nickname'] ?? '')) !== '' ? (string) $m['nickname'] : $user['display_name']),
            'text'            => ($group ? $user['display_name'] . ': ' : '') . $lead . $body,
            'prefix'          => ($group ? $user['display_name'] . ': ' : '') . $lead,
            'lead'            => $lead,
            'is_group'        => $group,
            'sender_id'       => (int) $m['sender_id'],
            'sender'          => $group ? (string) $user['display_name'] : (trim((string) ($m['nickname'] ?? '')) !== '' ? (string) $m['nickname'] : (string) $user['display_name']),
            'sender_avatar'   => $group ? $user['avatar_url'] : null,
            'body'            => $lead . $body,
            'attachment'      => self::attachment($m),
            'reply_to_me'     => $reply,
            'avatar_url'      => $group ? (Present::file($m['group_avatar']) ?? $user['avatar_url']) : $user['avatar_url'],
            'link'            => 'messages.php?c=' . (int) $m['conversation_id'],
            'encrypted'       => $m['e2ee_epoch'] !== null,
            'e2ee'            => $sealed,
            'at'              => Present::date($m['created_at']),
        ];
    }

    /**
     * Texto cifrado de un mensaje normal para que el teléfono lo descifre con la clave del chat (el servidor no puede
     * leerlo). Sin él quedan los mensajes de visualización única, las respuestas a historias y notas y los borrados.
     */
    private static function sealed(array $m, int $senderId): ?array
    {
        if (($m['e2ee_epoch'] ?? null) === null || !empty($m['view_once']) || $m['deleted_at'] !== null
            || ($m['context'] ?? null) !== null || ($m['story_id'] ?? null) !== null) {
            return null;
        }
        return ['epoch' => (int) $m['e2ee_epoch'], 'ciphertext' => (string) $m['body'], 'sender_id' => $senderId];
    }

    private static function messageText(array $m): string
    {
        $summary = Message::summary($m);
        $attachment = self::attachment($m);
        if ($attachment === 'poll') {
            $poll = json_decode((string) $m['poll'], true);
            $q = trim((string) ($poll['q'] ?? ''));
            $summary = t('📊 Encuesta') . ($q !== '' ? ': ' . mb_strimwidth($q, 0, 80, '…') : '');
        } elseif (in_array($attachment, ['image', 'video', 'voice', 'location', 'post'], true)) {
            $icon = match ($attachment) {
                'image' => '📷', 'video' => '🎥', 'voice' => '🎤', 'location' => '📍', default => '🔗',
            };
            $seconds = (int) ($m['media_duration'] ?? 0);
            if ($attachment === 'voice' && $seconds > 0) {
                $summary .= sprintf(' (%d:%02d)', intdiv($seconds, 60), $seconds % 60);
            }
            $summary = $icon . ' ' . $summary;
        }
        return match (true) {
            ($m['context'] ?? null) === 'story_reaction' => t('Reaccionó a tu historia: {text}', ['text' => $m['body']]),
            ($m['context'] ?? null) === 'note_reply'     => t('Respondió a tu nota: {text}', ['text' => $summary]),
            $m['story_id'] !== null                      => t('Respondió a tu historia: {text}', ['text' => $summary]),
            default                                      => $summary,
        };
    }

    private static function attachment(array $m): ?string
    {
        $mime = (string) ($m['media_mime'] ?? '');
        return match (true) {
            !empty($m['poll'])                         => 'poll',
            !empty($m['view_once'])                    => 'view_once',
            ($m['location_lat'] ?? null) !== null      => 'location',
            !empty($m['shared_post_id'])               => 'post',
            !empty($m['media_path']) && str_starts_with($mime, 'audio/') => 'voice',
            !empty($m['media_path']) && str_starts_with($mime, 'video/') => 'video',
            !empty($m['media_path'])                   => 'image',
            ($m['gif_kind'] ?? null) !== null          => (string) $m['gif_kind'],
            !empty($m['song_id'])                      => 'song',
            default                                    => null,
        };
    }

    /** @param list<string> $actions @return list<array{id: string, label: string}> */
    private static function actions(array $actions, string $type): array
    {
        return array_map(static fn (string $a): array => ['id' => $a, 'label' => NotificationCatalog::actionLabel($a, $type)], $actions);
    }

    private static function sentence(string $text): string
    {
        if ($text === '') {
            return $text;
        }
        return mb_strtoupper(mb_substr($text, 0, 1)) . mb_substr($text, 1);
    }

    /** Una línea natural para la alerta del sistema («Carlos te ha seguido»). */
    private static function activityHeadline(string $type, string $name, string $action): string
    {
        $action = rtrim($action, ". \t\n\r\0\x0B");
        if ($name === '' || $name === 'TREVIX') {
            return self::sentence($action);
        }
        // Los textos de los avisos continúan el nombre de la persona: «Carlos publicó un reel nuevo».
        if (str_starts_with($type, 'xmas_')) {
            return $name . ' · ' . self::sentence($action);
        }
        return $name . ' ' . mb_strtolower(mb_substr($action, 0, 1)) . mb_substr($action, 1);
    }
}
