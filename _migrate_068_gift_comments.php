<?php
declare(strict_types=1);

$token = 'cl068-' . hash('sha256', 'trevix-gift-comments-068');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');

use Trevix\Core\Database;

try {
    $pdo = Database::connection();
    $cols = $pdo->query("SHOW COLUMNS FROM comments LIKE 'gift_send_id'")->fetchAll();
    if ($cols === []) {
        $pdo->exec(
            "ALTER TABLE comments
             ADD COLUMN gift_send_id BIGINT UNSIGNED NULL COMMENT 'Regalo enviado sobre la publicación' AFTER gif_title,
             ADD KEY idx_comments_gift_send (gift_send_id)"
        );
        try {
            $pdo->exec(
                'ALTER TABLE comments
                 ADD CONSTRAINT fk_comments_gift_send FOREIGN KEY (gift_send_id) REFERENCES gift_sends (id) ON DELETE SET NULL'
            );
        } catch (Throwable $e) {
            echo "WARN FK: " . $e->getMessage() . "\n";
        }
        echo "OK: comments.gift_send_id añadido.\n";
    } else {
        echo "OK: comments.gift_send_id ya existía.\n";
    }
    @unlink(__FILE__);
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
