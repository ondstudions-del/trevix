<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Models\Model;
use Trevix\Models\PushDevice;

/**
 * Cron: avisa a los «padres» de una mascota activa cada ~6 h si la racha necesita cariño.
 * Sugerencias rotativas: mensaje, emote, story, comentario, publicación.
 */
final class PetAttentionPushService extends Model
{
    private const HOURS = 6;
    private const BATCH = 120;

    /** @var list<array{key:string, title:string, body:string}> */
    private const TIPS = [
        [
            'key'   => 'message',
            'title' => 'Tu mascota te necesita',
            'body'  => 'Envíense un mensaje en el chat para cuidar la racha.',
        ],
        [
            'key'   => 'emote',
            'title' => 'Un emote para la mascota',
            'body'  => 'Abrí el teclado › Mascota y envíen un emote 3D.',
        ],
        [
            'key'   => 'story',
            'title' => 'Cuiden la racha juntos',
            'body'  => 'Publiquen o reaccionen a una Story y cuéntenlo en el chat.',
        ],
        [
            'key'   => 'comment',
            'title' => 'Atención para la mascota',
            'body'  => 'Comenten una publicación y compartan el momento en el chat.',
        ],
        [
            'key'   => 'post',
            'title' => 'Su mascota pide cariño',
            'body'  => 'Hagan un post o compartan 2 publicaciones en este chat.',
        ],
    ];

    /** Tips para la app (mascota activa). */
    public static function tipsForApp(): array
    {
        $out = [];
        foreach (self::TIPS as $t) {
            $out[] = [
                'key'   => $t['key'],
                'title' => t($t['title']),
                'body'  => t($t['body']),
                'emoji' => match ($t['key']) {
                    'message' => '💬',
                    'emote'   => '🐾',
                    'story'   => '✨',
                    'comment' => '💭',
                    'post'    => '📝',
                    default   => '🔥',
                },
            ];
        }
        return $out;
    }

    /** @return array{sent:int, skipped:int, scanned:int} */
    public static function run(int $batch = self::BATCH): array
    {
        $batch = max(1, min(400, $batch));
        if (!Fcm::configured()) {
            return ['sent' => 0, 'skipped' => 0, 'scanned' => 0];
        }
        $hours = (int) self::HOURS;
        $rows = self::fetchAll(
            "SELECT p.conversation_id, p.pet_name, p.streak_days, u.user_id,
                    partner.user_id AS partner_id
             FROM conversation_pets p
             INNER JOIN conversation_pet_users u ON u.conversation_id = p.conversation_id
             INNER JOIN conversation_pet_users partner
               ON partner.conversation_id = p.conversation_id AND partner.user_id <> u.user_id
             INNER JOIN users usr ON usr.id = u.user_id AND usr.status = 'active'
             INNER JOIN conversation_participants cp
               ON cp.conversation_id = p.conversation_id AND cp.user_id = u.user_id AND cp.left_at IS NULL
             WHERE p.status = 'active'
               AND COALESCE(u.pet_attention_push, 1) = 1
               AND COALESCE(cp.is_muted, 0) = 0 AND cp.spam_state <> 1
               AND EXISTS (SELECT 1 FROM push_devices pd WHERE pd.user_id = u.user_id)
               AND (
                 u.active_on IS NULL OR u.active_on < CURDATE()
                 OR EXISTS (
                   SELECT 1 FROM conversations c
                   WHERE c.id = p.conversation_id
                     AND (c.last_message_at IS NULL OR c.last_message_at < DATE_SUB(NOW(), INTERVAL {$hours} HOUR))
                 )
               )
               AND NOT EXISTS (
                 SELECT 1 FROM pet_attention_push_sent s
                 WHERE s.user_id = u.user_id AND s.conversation_id = p.conversation_id
                   AND s.sent_at > DATE_SUB(NOW(), INTERVAL {$hours} HOUR)
               )
             ORDER BY COALESCE(
               (SELECT MAX(s2.sent_at) FROM pet_attention_push_sent s2
                WHERE s2.user_id = u.user_id AND s2.conversation_id = p.conversation_id),
               '1970-01-01'
             ) ASC
             LIMIT " . $batch
        );

        $stats = ['sent' => 0, 'skipped' => 0, 'scanned' => count($rows)];
        foreach ($rows as $i => $row) {
            $tip = self::TIPS[$i % count(self::TIPS)];
            if (self::sendToUser($row, $tip)) {
                ++$stats['sent'];
            } else {
                ++$stats['skipped'];
            }
        }
        return $stats;
    }

    /** @param array<string,mixed> $row */
    private static function sendToUser(array $row, array $tip): bool
    {
        $userId = (int) ($row['user_id'] ?? 0);
        $conversationId = (int) ($row['conversation_id'] ?? 0);
        if ($userId < 1 || $conversationId < 1) {
            return false;
        }
        $devices = PushDevice::forUsers([$userId]);
        if ($devices === []) {
            return false;
        }
        $petName = trim((string) ($row['pet_name'] ?? ''));
        if ($petName === '') {
            $petName = 'Tu mascota';
        }
        $streak = (int) ($row['streak_days'] ?? 0);
        $title = t($tip['title']);
        $body = t($tip['body']);
        if ($streak > 0) {
            $body .= ' · ' . t('Racha: {n} días', ['n' => (string) $streak]);
        }
        $link = 'messages.php?c=' . $conversationId;
        $messages = [];
        foreach ($devices as $i => $device) {
            $platform = strtolower((string) ($device['platform'] ?? ''));
            $data = [
                'type'            => 'pet_attention',
                'conversation_id' => (string) $conversationId,
                'tip_key'         => (string) $tip['key'],
                'pet_name'        => $petName,
                'trevix_link'     => $link,
            ];
            $msg = [
                'token' => (string) $device['fcm_token'],
                'data'  => $data,
                'notification' => [
                    'title' => $title,
                    'body'  => $body,
                ],
                'android' => [
                    'priority' => 'HIGH',
                    'notification' => [
                        'channel_id' => 'trevix_default',
                        'sound'      => 'default',
                    ],
                ],
                'apns' => [
                    'headers' => ['apns-priority' => '10', 'apns-push-type' => 'alert'],
                    'payload' => [
                        'aps' => [
                            'alert' => ['title' => $title, 'body' => $body],
                            'sound' => 'default',
                        ],
                        'type'            => 'pet_attention',
                        'conversation_id' => (string) $conversationId,
                        'tip_key'         => (string) $tip['key'],
                        'trevix_link'     => $link,
                    ],
                ],
            ];
            if ($platform === 'android') {
                // Mantener notification para que se vea aunque la app esté cerrada.
            }
            $messages['pa' . $userId . '_' . $i] = $msg;
        }
        PushNotifier::record(Fcm::sendMany($messages), []);
        self::execute(
            'INSERT INTO pet_attention_push_sent (user_id, conversation_id, tip_key) VALUES (?, ?, ?)',
            [$userId, $conversationId, (string) $tip['key']]
        );
        return true;
    }
}
