<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Api\Present;
use Trevix\Core\ActionError;
use Trevix\Core\Database;
use Trevix\Models\PetGame;

/** TREVIX DRAGON: perfil, niveles del dragón, validación de partidas y recursos descargables. */
final class PetGameService
{
    /** Subir al cambiar modelos: la app vuelve a descargar lo modificado. */
    public const ASSET_VERSION = 2;

    /** Puntos acumulados necesarios para cada nivel del dragón. */
    private const LEVELS = [
        ['level' => 1, 'name' => 'Dragón principiante', 'min' => 0],
        ['level' => 2, 'name' => 'Dragón aprendiz', 'min' => 1500],
        ['level' => 3, 'name' => 'Dragón explorador', 'min' => 5000],
        ['level' => 4, 'name' => 'Dragón aventurero', 'min' => 12000],
        ['level' => 5, 'name' => 'Dragón experto', 'min' => 25000],
        ['level' => 6, 'name' => 'Dragón legendario', 'min' => 50000],
    ];

    private const FILES = [
        'dragon_fly.glb', 'wyvern_fly.glb', 'eagle.glb', 'bat.glb', 'bee.glb', 'dragonfly.glb', 'gem.glb', 'gem_ruby.glb', 'chest.glb',
        'pu_magnet.glb', 'pu_shield.glb', 'pu_boost.glb', 'pu_mult.glb', 'pu_energy.glb',
        'tree_spring.glb', 'tree_summer.glb', 'tree_autumn.glb', 'tree_winter.glb', 'fir_snow.glb', 'pine_tall.glb', 'pine_wide.glb',
        'oak.glb', 'birch.glb', 'boulder.glb', 'snowman.glb', 'pumpkin.glb', 'tulips.glb',
        'balloon_red.glb', 'balloon_blue.glb', 'balloon_sun.glb', 'balloon_basket.glb',
        'Pterodactylus.glb', 'Oviraptor.glb', 'Plesiosaurus.glb', 'Carnotaurus.glb', 'Trex.glb', 'Spinosaurus.glb',
        'GolofaBeetle.glb', 'AtlasBeetle.glb', 'RainbowScarab.glb', 'TitanBeetle.glb', 'HarlequinBeetle.glb',
        'Manticora.glb', 'Asianladybeetle.glb', 'RoseChafer.glb',
    ];

    public static function profile(int $userId): array
    {
        $row = PetGame::profile($userId) ?? [];
        $points = (int) ($row['total_points'] ?? 0);
        $cur = self::LEVELS[0];
        $next = null;
        foreach (self::LEVELS as $i => $lv) {
            if ($points >= $lv['min']) {
                $cur = $lv;
                $next = self::LEVELS[$i + 1] ?? null;
            }
        }
        $span = $next !== null ? max(1, $next['min'] - $cur['min']) : 1;
        $progress = $next !== null ? min(1.0, ($points - $cur['min']) / $span) : 1.0;
        return [
            'level'         => $cur['level'],
            'level_name'    => $cur['name'],
            'next_level'    => $next['level'] ?? null,
            'next_name'     => $next['name'] ?? null,
            'next_at'       => $next['min'] ?? null,
            'level_min'     => $cur['min'],
            'progress'      => round($progress, 4),
            'total_points'  => $points,
            'total_coins'   => (int) ($row['total_coins'] ?? 0),
            'total_enemies' => (int) ($row['total_enemies'] ?? 0),
            'best_score'    => (int) ($row['best_score'] ?? 0),
            'best_distance' => (int) ($row['best_distance'] ?? 0),
            'games_played'  => (int) ($row['games_played'] ?? 0),
            'levels'        => self::LEVELS,
        ];
    }

    /** Registra una partida (idempotente por run_id). Los valores se acotan según la duración. */
    public static function submitRun(int $userId, string $runId, int $score, int $coins, int $distance, int $enemies, int $duration): array
    {
        $runId = preg_replace('/[^A-Za-z0-9_\-]/', '', $runId) ?? '';
        if ($runId === '' || strlen($runId) > 48) {
            throw ActionError::field('run_id', 'Partida no válida.');
        }
        $duration = max(1, min(3600, $duration));
        $score = max(0, min($score, $duration * 700 + 1000));
        $coins = max(0, min($coins, $duration * 5 + 10));
        $distance = max(0, min($distance, $duration * 80 + 120));
        $enemies = max(0, min($enemies, $duration * 2 + 5));

        Database::transaction(static function () use ($userId, $runId, $score, $coins, $distance, $enemies, $duration): void {
            if (PetGame::runExists($userId, $runId)) {
                return;
            }
            PetGame::insertRun($userId, $runId, $score, $coins, $distance, $enemies, $duration);
            PetGame::addToProfile($userId, $score, $coins, $distance, $enemies);
        });
        return self::profile($userId);
    }

    /** Modelos 3D del juego (la app los guarda en el teléfono y juega sin conexión). */
    public static function assets(): array
    {
        $root = dirname(__DIR__, 2) . '/assets/pets/game/';
        $out = [];
        foreach (self::FILES as $file) {
            $path = $root . $file;
            if (!is_file($path)) {
                continue;
            }
            $out[] = [
                'key'    => pathinfo($file, PATHINFO_FILENAME),
                'file'   => $file,
                'url'    => Present::file('assets/pets/game/' . $file),
                'bytes'  => filesize($path),
                'sha256' => hash_file('sha256', $path),
            ];
        }
        return ['version' => self::ASSET_VERSION, 'assets' => $out];
    }
}
