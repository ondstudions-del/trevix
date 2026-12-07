<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Perfil y partidas de TREVIX DRAGON. */
final class PetGame extends Model
{
    public static function profile(int $userId): ?array
    {
        return self::fetchOne('SELECT * FROM pet_game_profiles WHERE user_id = ?', [$userId]);
    }

    public static function runExists(int $userId, string $runId): bool
    {
        return self::fetchValue('SELECT 1 FROM pet_game_runs WHERE user_id = ? AND run_id = ?', [$userId, $runId]) !== false;
    }

    public static function insertRun(int $userId, string $runId, int $score, int $coins, int $distance, int $enemies, int $duration): void
    {
        self::execute(
            'INSERT INTO pet_game_runs (user_id, run_id, score, coins, distance, enemies, duration) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [$userId, $runId, $score, $coins, $distance, $enemies, $duration]
        );
    }

    public static function addToProfile(int $userId, int $score, int $coins, int $distance, int $enemies): void
    {
        self::execute(
            'INSERT INTO pet_game_profiles (user_id, total_points, total_coins, total_enemies, best_score, best_distance, games_played)
             VALUES (?, ?, ?, ?, ?, ?, 1)
             ON DUPLICATE KEY UPDATE
                total_points = total_points + VALUES(total_points),
                total_coins = total_coins + VALUES(total_coins),
                total_enemies = total_enemies + VALUES(total_enemies),
                best_score = GREATEST(best_score, VALUES(best_score)),
                best_distance = GREATEST(best_distance, VALUES(best_distance)),
                games_played = games_played + 1',
            [$userId, $score, $coins, $enemies, $score, $distance]
        );
    }
}
