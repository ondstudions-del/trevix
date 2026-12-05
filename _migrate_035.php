<?php
declare(strict_types=1);

/**
 * One-shot: crea android_early_access. Se borra solo si termina bien.
 * Uso: /_migrate_035.php?t=TOKEN
 */
$token = 'ea035-' . hash('sha256', 'trevix-android-early-access-035');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

$sql = <<<'SQL'
CREATE TABLE IF NOT EXISTS android_early_access (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    full_name        VARCHAR(120)    NOT NULL,
    email            VARCHAR(190)    NOT NULL,
    status           ENUM('pending', 'accepted', 'rejected') NOT NULL DEFAULT 'pending',
    reviewed_by      BIGINT UNSIGNED NULL,
    reviewed_at      DATETIME        NULL,
    resolution_note  VARCHAR(500)    NULL,
    ip               VARBINARY(16)   NULL,
    created_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_android_early_email (email),
    KEY idx_android_early_status (status, id),
    CONSTRAINT fk_android_early_reviewer FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
SQL;

header('Content-Type: text/plain; charset=utf-8');
try {
    Database::connection()->exec($sql);
    @unlink(__FILE__);
    echo "OK: android_early_access\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
