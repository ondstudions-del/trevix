<?php
declare(strict_types=1);

$token = 'cl045-' . hash('sha256', 'trevix-colaborador-solicitudes-045');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;
use Trevix\Models\AppSetting;

$statements = [
    "CREATE TABLE IF NOT EXISTS collaborator_applications (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        user_id BIGINT UNSIGNED NOT NULL,
        status ENUM('pending', 'approved', 'rejected') NOT NULL DEFAULT 'pending',
        fee_cents INT UNSIGNED NOT NULL DEFAULT 1000,
        fee_paid TINYINT(1) NOT NULL DEFAULT 0,
        wallet_tx_id BIGINT UNSIGNED NULL DEFAULT NULL,
        note VARCHAR(500) NULL DEFAULT NULL,
        review_note VARCHAR(500) NULL DEFAULT NULL,
        reviewed_by BIGINT UNSIGNED NULL DEFAULT NULL,
        reviewed_at DATETIME NULL DEFAULT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_collab_app_user (user_id, status),
        KEY idx_collab_app_status (status, created_at),
        CONSTRAINT fk_collab_app_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
        CONSTRAINT fk_collab_app_reviewer FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
    "ALTER TABLE users ADD COLUMN collaborator_boost_at DATETIME NULL DEFAULT NULL AFTER following_count",
];

$settings = [
    'collab_min_followers' => '500',
    'collab_min_avg_views' => '100',
    'collab_views_days'    => '7',
    'collab_commission'    => '20',
    'collab_apply_fee'     => '10',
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
    foreach ($settings as $key => $value) {
        AppSetting::set($key, $value);
        echo "SET $key=$value\n";
    }
    @unlink(__FILE__);
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
