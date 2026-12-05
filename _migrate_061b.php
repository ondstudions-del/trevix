<?php
declare(strict_types=1);

$token = 'cl061b-' . hash('sha256', 'trevix-michael-ai-061b-column');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

try {
    $db = Database::connection();
    $exists = (int) $db->query(
        "SELECT COUNT(*) FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = DATABASE()
           AND TABLE_NAME = 'messages'
           AND COLUMN_NAME = 'sent_by_michael'"
    )->fetchColumn();

    if ($exists === 0) {
        $db->exec(
            "ALTER TABLE messages
             ADD COLUMN sent_by_michael TINYINT(1) NOT NULL DEFAULT 0
             COMMENT 'Respuesta automática de la cuenta conversacional vinculada'
             AFTER sent_by_ix"
        );
        echo "061b OK: columna sent_by_michael creada\n";
    } else {
        echo "061b OK: columna sent_by_michael ya existía\n";
    }

    foreach (['michael_memory', 'michael_chat_state', 'michael_admin_log'] as $table) {
        $t = (int) $db->query(
            "SELECT COUNT(*) FROM information_schema.TABLES
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = " . $db->quote($table)
        )->fetchColumn();
        echo $t === 1 ? "OK table $table\n" : "MISSING table $table\n";
    }
} catch (Throwable $e) {
    http_response_code(500);
    echo '061b FAIL: ' . $e->getMessage();
}
