<?php
declare(strict_types=1);

$token = 'cl044-' . hash('sha256', 'trevix-restricciones-comunidades-044');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$statements = [
    "ALTER TABLE users
        ADD COLUMN restricted_until DATETIME NULL DEFAULT NULL AFTER suspension_reason",
    "ALTER TABLE users
        ADD COLUMN restriction_reason VARCHAR(500) NULL DEFAULT NULL AFTER restricted_until",
    "ALTER TABLE users
        ADD COLUMN restriction_parts JSON NULL DEFAULT NULL AFTER restriction_reason",
    "ALTER TABLE communities
        ADD COLUMN color VARCHAR(20) NULL DEFAULT NULL AFTER category",
    "ALTER TABLE communities
        ADD COLUMN location VARCHAR(120) NULL DEFAULT NULL AFTER color",
    "ALTER TABLE communities
        ADD COLUMN hidden TINYINT(1) NOT NULL DEFAULT 0 AFTER visibility",
    "ALTER TABLE communities
        ADD COLUMN welcome_message TEXT NULL DEFAULT NULL AFTER description",
    "ALTER TABLE communities
        ADD COLUMN settings JSON NULL DEFAULT NULL AFTER welcome_message",
    "CREATE TABLE IF NOT EXISTS community_rules (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        community_id BIGINT UNSIGNED NOT NULL,
        title VARCHAR(50) NOT NULL,
        body VARCHAR(500) NOT NULL,
        position TINYINT UNSIGNED NOT NULL DEFAULT 0,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_community_rules_community (community_id, position),
        CONSTRAINT fk_community_rules_community FOREIGN KEY (community_id) REFERENCES communities (id) ON DELETE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
];

$already = [1060, 1061, 1050, 1826];
try {
    $pdo = Database::connection();
    foreach ($statements as $i => $sql) {
        try {
            $pdo->exec($sql);
            echo 'OK #' . ($i + 1) . "\n";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            if (in_array($code, $already, true)) {
                echo 'SKIP #' . ($i + 1) . ': ' . $e->getMessage() . "\n";
                continue;
            }
            throw $e;
        }
    }
    @unlink(__FILE__);
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
