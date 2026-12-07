<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl074-pet-game-3f9a1c5e7b2d4086a1b3c5d7e9f0a2b4c6d8e0f1a3b5c7d9e1f3a5b7c9d1e3f') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    $pdo = Database::connection();
    $pdo->exec(
        "CREATE TABLE IF NOT EXISTS pet_game_profiles (
    user_id        BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    total_points   BIGINT UNSIGNED NOT NULL DEFAULT 0,
    total_coins    BIGINT UNSIGNED NOT NULL DEFAULT 0,
    total_enemies  BIGINT UNSIGNED NOT NULL DEFAULT 0,
    best_score     INT UNSIGNED NOT NULL DEFAULT 0,
    best_distance  INT UNSIGNED NOT NULL DEFAULT 0,
    games_played   INT UNSIGNED NOT NULL DEFAULT 0,
    updated_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_pet_game_prof_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci"
    );
    echo "OK table pet_game_profiles\n";
    $pdo->exec(
        "CREATE TABLE IF NOT EXISTS pet_game_runs (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    user_id     BIGINT UNSIGNED NOT NULL,
    run_id      VARCHAR(48) NOT NULL,
    score       INT UNSIGNED NOT NULL DEFAULT 0,
    coins       INT UNSIGNED NOT NULL DEFAULT 0,
    distance    INT UNSIGNED NOT NULL DEFAULT 0,
    enemies     INT UNSIGNED NOT NULL DEFAULT 0,
    duration    INT UNSIGNED NOT NULL DEFAULT 0,
    created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_pet_game_run (user_id, run_id),
    KEY idx_pet_game_runs_user_time (user_id, created_at),
    CONSTRAINT fk_pet_game_run_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci"
    );
    echo "OK table pet_game_runs\n";
    echo "DONE 074\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
