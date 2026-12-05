<?php
declare(strict_types=1);

$token = 'cl037-' . hash('sha256', 'trevix-grupos-envio-encuestas-037');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit('missing');
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');

try {
    $pdo = Database::connection();
    $out = [];

    $col = $pdo->query("SHOW COLUMNS FROM conversations LIKE 'send_policy'")->fetch();
    if (!$col) {
        $pdo->exec("ALTER TABLE conversations
          ADD COLUMN send_policy ENUM('all', 'admins') NOT NULL DEFAULT 'all'
            COMMENT 'Grupos: all = todos escriben; admins = solo administradores'
            AFTER visibility");
        $out[] = 'OK: conversations.send_policy';
    } else {
        $out[] = 'SKIP: conversations.send_policy';
    }

    $col = $pdo->query("SHOW COLUMNS FROM messages LIKE 'poll'")->fetch();
    if (!$col) {
        $pdo->exec("ALTER TABLE messages
          ADD COLUMN poll JSON NULL COMMENT 'Encuesta: {\"q\":\"…\",\"opts\":[\"a\",\"b\"],\"multi\":false}' AFTER body");
        $out[] = 'OK: messages.poll';
    } else {
        $out[] = 'SKIP: messages.poll';
    }

    $table = $pdo->query("SHOW TABLES LIKE 'message_poll_votes'")->fetch();
    if (!$table) {
        $pdo->exec("CREATE TABLE message_poll_votes (
            message_id   BIGINT UNSIGNED NOT NULL,
            user_id      BIGINT UNSIGNED NOT NULL,
            option_index TINYINT UNSIGNED NOT NULL,
            created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (message_id, user_id),
            KEY idx_message_poll_votes_option (message_id, option_index),
            CONSTRAINT fk_message_poll_votes_message FOREIGN KEY (message_id) REFERENCES messages (id) ON DELETE CASCADE,
            CONSTRAINT fk_message_poll_votes_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
        $out[] = 'OK: message_poll_votes';
    } else {
        $out[] = 'SKIP: message_poll_votes';
    }

    @unlink(__FILE__);
    echo implode("\n", $out) . "\nDONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
