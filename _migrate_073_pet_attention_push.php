<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl073-pet-attn-7c9e1a2b3d4f5e60718293a4b5c6d7e8f901a2b3c4d5e6f708192a3b4c5d6e7') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    $pdo = Database::connection();
    $col = $pdo->query("SHOW COLUMNS FROM conversation_pet_users LIKE 'pet_attention_push'")->fetch();
    if ($col === false) {
        $pdo->exec(
            "ALTER TABLE conversation_pet_users
             ADD COLUMN pet_attention_push TINYINT(1) NOT NULL DEFAULT 1
             COMMENT '1 = recibir avisos push cada 6h para cuidar la racha'
             AFTER pet_hidden"
        );
        echo "OK column pet_attention_push\n";
    } else {
        echo "SKIP column pet_attention_push\n";
    }
    $pdo->exec(
        "CREATE TABLE IF NOT EXISTS pet_attention_push_sent (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    user_id          BIGINT UNSIGNED NOT NULL,
    conversation_id  BIGINT UNSIGNED NOT NULL,
    tip_key          VARCHAR(32) NOT NULL,
    sent_at          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY idx_pet_attn_user_conv_time (user_id, conversation_id, sent_at),
    KEY idx_pet_attn_sent_at (sent_at),
    CONSTRAINT fk_pet_attn_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_pet_attn_conv FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci"
    );
    echo "OK table pet_attention_push_sent\n";
    echo "DONE 073\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
