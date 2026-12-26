<?php
declare(strict_types=1);

namespace Trevix\Models;

/**
 * Traducción automática de mensajes sin cifrar, una por idioma; se rehace si se edita el texto (body_hash).
 * body NULL: el mensaje ya estaba en ese idioma.
 */
final class MessageTranslation extends Model
{
    /**
     * Mensajes que la persona puede leer (participa, entró antes de que se enviaran, no borrados ni de una vista).
     *
     * @param list<int> $ids
     * @return array<int, array{id: int, body: ?string, e2ee: bool}>
     */
    public static function readable(int $viewerId, array $ids): array
    {
        if ($ids === []) {
            return [];
        }
        $rows = self::fetchAll(
            "SELECT m.id, m.body, m.e2ee_epoch FROM messages m
             JOIN conversation_participants cp ON cp.conversation_id = m.conversation_id AND cp.user_id = ? AND cp.left_at IS NULL
             WHERE m.id IN (" . implode(',', array_fill(0, count($ids), '?')) . ")
               AND m.kind = 'message' AND m.deleted_at IS NULL AND (m.view_once IS NULL OR m.view_once = 0)
               AND m.created_at >= cp.joined_at AND (m.sender_id IS NULL OR m.sender_id <> ?)",
            [$viewerId, ...$ids, $viewerId]
        );
        $out = [];
        foreach ($rows as $r) {
            $out[(int) $r['id']] = ['id' => (int) $r['id'], 'body' => $r['body'], 'e2ee' => $r['e2ee_epoch'] !== null];
        }
        return $out;
    }

    /** @param list<int> $ids @return array<int, array{body_hash: string, body: ?string}> */
    public static function many(array $ids, string $lang): array
    {
        if ($ids === []) {
            return [];
        }
        $rows = self::fetchAll(
            'SELECT message_id, body_hash, body FROM message_translations
             WHERE lang = ? AND message_id IN (' . implode(',', array_fill(0, count($ids), '?')) . ')',
            [$lang, ...$ids]
        );
        $out = [];
        foreach ($rows as $r) {
            $out[(int) $r['message_id']] = ['body_hash' => (string) $r['body_hash'], 'body' => $r['body']];
        }
        return $out;
    }

    public static function save(int $messageId, string $lang, string $hash, ?string $sourceLang, ?string $body): void
    {
        self::execute(
            'INSERT INTO message_translations (message_id, lang, body_hash, source_lang, body) VALUES (?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE body_hash = VALUES(body_hash), source_lang = VALUES(source_lang), body = VALUES(body), created_at = NOW()',
            [$messageId, $lang, $hash, $sourceLang, $body]
        );
    }
}
