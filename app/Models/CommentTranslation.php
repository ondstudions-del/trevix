<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Traducciones con IA de comentarios (misma lógica que post_translations). */
final class CommentTranslation extends Model
{
    public static function find(int $commentId, string $lang, string $sourceHash): ?array
    {
        return self::fetchOne(
            'SELECT body, source_lang FROM comment_translations WHERE comment_id = ? AND target_lang = ? AND source_hash = ? LIMIT 1',
            [$commentId, $lang, $sourceHash]
        );
    }

    public static function save(int $commentId, string $lang, ?string $sourceLang, string $sourceHash, string $body): void
    {
        self::execute(
            'INSERT INTO comment_translations (comment_id, target_lang, source_lang, source_hash, body) VALUES (?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE source_lang = VALUES(source_lang), source_hash = VALUES(source_hash), body = VALUES(body), created_at = NOW()',
            [$commentId, $lang, $sourceLang, $sourceHash, $body]
        );
    }
}