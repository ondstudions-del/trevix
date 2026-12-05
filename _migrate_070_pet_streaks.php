<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl070-pet-streaks-8f3a2b1c9d4e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f8') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    $pdo = Database::connection();
    $statements = [
        "CREATE TABLE IF NOT EXISTS conversation_pets (
    conversation_id BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    status        ENUM('invite', 'active', 'declined') NOT NULL DEFAULT 'invite',
    invited_by    BIGINT UNSIGNED NULL,
    pet_name      VARCHAR(40) NULL,
    stage         ENUM('egg', 'baby') NOT NULL DEFAULT 'egg',
    streak_days   INT UNSIGNED NOT NULL DEFAULT 0,
    growth_points INT UNSIGNED NOT NULL DEFAULT 0,
    growth_level  INT UNSIGNED NOT NULL DEFAULT 1,
    last_streak_on DATE NULL,
    user_a_id     BIGINT UNSIGNED NOT NULL,
    user_b_id     BIGINT UNSIGNED NOT NULL,
    hatched_at    DATETIME NULL,
    created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_conv_pets_conv FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
        "CREATE TABLE IF NOT EXISTS conversation_pet_users (
    conversation_id BIGINT UNSIGNED NOT NULL,
    user_id         BIGINT UNSIGNED NOT NULL,
    accepted_at     DATETIME NULL,
    declined_at     DATETIME NULL,
    pet_hidden      TINYINT(1) NOT NULL DEFAULT 0,
    active_on       DATE NULL,
    PRIMARY KEY (conversation_id, user_id),
    CONSTRAINT fk_conv_pet_users_conv FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE,
    CONSTRAINT fk_conv_pet_users_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
        "CREATE TABLE IF NOT EXISTS conversation_pet_missions (
    conversation_id BIGINT UNSIGNED NOT NULL,
    mission_date    DATE NOT NULL,
    mission_key     VARCHAR(32) NOT NULL,
    progress        INT UNSIGNED NOT NULL DEFAULT 0,
    goal            INT UNSIGNED NOT NULL DEFAULT 1,
    completed_at    DATETIME NULL,
    PRIMARY KEY (conversation_id, mission_date, mission_key),
    CONSTRAINT fk_conv_pet_missions_conv FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
    ];
    foreach ($statements as $stmt) {
        $pdo->exec($stmt);
    }
    echo "OK conversation pet streaks migration 070\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}