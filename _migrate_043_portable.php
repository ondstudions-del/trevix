<?php
declare(strict_types=1);

$token = 'cl043-' . hash('sha256', 'trevix-profile-photo-comments-043');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$statements = [
    "ALTER TABLE profile_photo_comments
        ADD COLUMN parent_id BIGINT UNSIGNED NULL AFTER user_id",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN gif_id VARCHAR(64) NULL AFTER body",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN gif_kind VARCHAR(20) NULL AFTER gif_id",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN gif_url VARCHAR(500) NULL AFTER gif_kind",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN gif_width INT UNSIGNED NULL AFTER gif_url",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN gif_height INT UNSIGNED NULL AFTER gif_width",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN gif_title VARCHAR(255) NULL AFTER gif_height",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN media_path VARCHAR(500) NULL AFTER gif_title",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN media_width INT UNSIGNED NULL AFTER media_path",
    "ALTER TABLE profile_photo_comments
        ADD COLUMN media_height INT UNSIGNED NULL AFTER media_width",
    "ALTER TABLE profile_photo_comments
        ADD KEY idx_profile_photo_comments_parent (owner_id, kind, parent_id, id)",
    "CREATE TABLE IF NOT EXISTS profile_photo_comment_reactions (
        comment_id BIGINT UNSIGNED NOT NULL,
        user_id    BIGINT UNSIGNED NOT NULL,
        value      ENUM('like', 'dislike') NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (comment_id, user_id),
        KEY idx_ppc_reactions_user (user_id),
        CONSTRAINT fk_ppc_reactions_comment FOREIGN KEY (comment_id) REFERENCES profile_photo_comments (id) ON DELETE CASCADE,
        CONSTRAINT fk_ppc_reactions_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
];

$already = [1060, 1061, 1050, 1826];
try {
    $pdo = Database::connection();
    foreach ($statements as $i => $sql) {
        try {
            $pdo->exec($sql);
            echo "OK #" . ($i + 1) . "\n";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            if (in_array($code, $already, true)) {
                echo "SKIP #" . ($i + 1) . ": " . $e->getMessage() . "\n";
                continue;
            }
            throw $e;
        }
    }
    @unlink(__FILE__);
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo "FAIL: " . $e->getMessage() . "\n";
}
