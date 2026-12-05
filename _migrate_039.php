<?php
declare(strict_types=1);

$token = 'cl039-' . hash('sha256', 'trevix-vincriptar-039');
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

    $table = $pdo->query("SHOW TABLES LIKE 'device_link_challenges'")->fetch();
    if (!$table) {
        $pdo->exec("CREATE TABLE device_link_challenges (
            id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            code            CHAR(8)         NOT NULL COMMENT 'Código VINCODE / entrada manual (Crockford)',
            host_user_id    BIGINT UNSIGNED NULL COMMENT 'Cuenta que autoriza (NULL hasta escaneo)',
            status          ENUM('pending', 'claimed', 'approved', 'expired', 'cancelled') NOT NULL DEFAULT 'pending',
            guest_device_name VARCHAR(120)  NULL COMMENT 'Dispositivo solicitante',
            guest_device_type VARCHAR(20)   NULL,
            guest_ip        VARCHAR(45)     NULL,
            token_plain     VARCHAR(96)     NULL COMMENT 'Token trx_ emitido al aprobar (una sola entrega)',
            token_id        BIGINT UNSIGNED NULL,
            expires_at      DATETIME        NOT NULL,
            claimed_at      DATETIME        NULL,
            approved_at     DATETIME        NULL,
            created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            UNIQUE KEY uq_device_link_code (code),
            KEY idx_device_link_host (host_user_id, status),
            KEY idx_device_link_expires (expires_at),
            CONSTRAINT fk_device_link_host FOREIGN KEY (host_user_id) REFERENCES users (id) ON DELETE CASCADE,
            CONSTRAINT fk_device_link_token FOREIGN KEY (token_id) REFERENCES api_tokens (id) ON DELETE SET NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
        $out[] = 'OK: device_link_challenges (create)';
    } else {
        $col = $pdo->query("SHOW COLUMNS FROM device_link_challenges LIKE 'host_user_id'")->fetch(PDO::FETCH_ASSOC);
        $nullable = is_array($col) && strtoupper((string) ($col['Null'] ?? '')) === 'YES';
        if (!$nullable) {
            try {
                $pdo->exec('ALTER TABLE device_link_challenges DROP FOREIGN KEY fk_device_link_host');
                $out[] = 'OK: drop fk_device_link_host';
            } catch (Throwable $e) {
                $out[] = 'SKIP drop fk: ' . $e->getMessage();
            }
            $pdo->exec("ALTER TABLE device_link_challenges
              MODIFY COLUMN host_user_id BIGINT UNSIGNED NULL
                COMMENT 'Cuenta que autoriza (NULL hasta que escanea el VINCODE)'");
            $out[] = 'OK: host_user_id NULL';
            try {
                $pdo->exec('ALTER TABLE device_link_challenges
                  ADD CONSTRAINT fk_device_link_host
                  FOREIGN KEY (host_user_id) REFERENCES users (id) ON DELETE CASCADE');
                $out[] = 'OK: re-add fk_device_link_host';
            } catch (Throwable $e) {
                $out[] = 'SKIP re-add fk: ' . $e->getMessage();
            }
        } else {
            $out[] = 'SKIP: host_user_id already nullable';
        }
        $pdo->exec("ALTER TABLE device_link_challenges
          MODIFY COLUMN code CHAR(8) NOT NULL COMMENT 'Código VINCODE / entrada manual (Crockford)',
          MODIFY COLUMN guest_device_name VARCHAR(120) NULL COMMENT 'Dispositivo solicitante (genera VINCODE)',
          MODIFY COLUMN guest_device_type VARCHAR(20) NULL");
        $out[] = 'OK: comments/columns refresh';
    }

    @unlink(__FILE__);
    echo implode("\n", $out) . "\nDONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
