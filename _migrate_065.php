<?php
declare(strict_types=1);

$token = 'cl065-' . hash('sha256', 'trevix-community-verified-065');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$already = [1060, 1050, 1061, 1826];
$sqls = [
    "ALTER TABLE communities ADD COLUMN is_verified TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Distintivo verificado' AFTER posts_count",
    "CREATE TABLE IF NOT EXISTS community_staff_alerts (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        community_id BIGINT UNSIGNED NOT NULL,
        message VARCHAR(500) NOT NULL,
        created_by BIGINT UNSIGNED NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_csa_community (community_id, created_at),
        CONSTRAINT fk_csa_community FOREIGN KEY (community_id) REFERENCES communities (id) ON DELETE CASCADE,
        CONSTRAINT fk_csa_staff FOREIGN KEY (created_by) REFERENCES users (id) ON DELETE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
];

try {
    $pdo = Database::connection();
    foreach ($sqls as $sql) {
        try {
            $pdo->exec($sql);
            echo "OK\n";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            if (in_array($code, $already, true)) {
                echo "SKIP ($code)\n";
                continue;
            }
            throw $e;
        }
    }
    echo "DONE (ALTER notifications enum: ejecutar manualmente si falta community_staff_alert)\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'ERROR: ' . $e->getMessage() . "\n";
}