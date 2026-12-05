<?php
declare(strict_types=1);

namespace Trevix\Models;

use Trevix\Core\Database;

/** Catálogo de emotes 3D de mascota (Gobkit). */
final class PetEmote extends Model
{
    public const PRICE_CENTS = 50;

    /** @return list<array{key:string, name_es:string, pack:string, seasonal:int, season_month:?int, free:int, sort_order:int}> */
    public static function catalogSeed(): array
    {
        $birds = [
            ['puffin', 'Frailecillo', 1],
            ['frigatebird', 'Fragata', 2],
            ['gouldian_finch', 'Pinzón de Gould', 3],
            ['greathornbill', 'Cálao', 4],
            ['pigeon', 'Paloma', 5],
            ['rockhopper_penguin', 'Pingüino saltarín', 6],
            ['sacred_ibis', 'Ibis sagrado', 7],
            ['stellers_sea_eagle', 'Águila de Steller', 8],
            ['turaco', 'Turaco', 9],
            ['goldenpheasant', 'Faisán dorado', 10],
        ];
        $dinos = [
            ['ankylosaurus', 'Anquilosaurio', 20],
            ['carnotaurus', 'Carnotauro', 21],
            ['oviraptor', 'Oviraptor', 22],
            ['pachycephalosaurus', 'Paquicefalosaurio', 23],
            ['plesiosaurus', 'Plesiosaurio', 24],
            ['pterodactylus', 'Pterodáctilo', 25],
            ['spinosaurus', 'Espinosaurio', 26],
            ['stegosaurus', 'Estegosaurio', 27],
            ['trex', 'Tiranosaurio', 28],
            ['triceratops', 'Tricerátops', 29],
        ];
        $animals = [
            ['agentowl', 'Búho agente', 40],
            ['asian_elephant', 'Elefante asiático', 41],
            ['axolotl', 'Ajolote', 42],
            ['barn_owl', 'Lechuza', 43],
            ['black_wolf', 'Lobo negro', 44],
            ['bunnykit', 'Conejito', 45],
            ['chimpanzee', 'Chimpancé', 46],
            ['goldfish', 'Pez dorado', 47],
            ['ostrich', 'Avestruz', 48],
            ['sun_bear', 'Oso malayo', 49],
        ];
        $xmas = [
            ['cocoa_stall_girl', 'Vendedora de cacao', 60],
            ['fir_tree_seller', 'Vendedor de abetos', 61],
            ['gift_pile_dad', 'Papá y regalos', 62],
            ['gingerbread_baker', 'Panadero de jengibre', 63],
            ['kettle_volunteer', 'Voluntaria del pesebre', 64],
            ['market_caroler', 'Cantante navideño', 65],
            ['nutcracker_busker', 'Cascanueces músico', 66],
            ['rink_skater', 'Patinador del hielo', 67],
        ];
        $freeKeys = ['puffin', 'trex', 'bunnykit', 'gingerbread_baker', 'axolotl'];
        $out = [];
        foreach ([['gobkit-animal013', $birds, 0], ['gobkit-dino', $dinos, 0], ['gobkit-animal010', $animals, 0], ['gobkit-human025', $xmas, 1]] as [$pack, $rows, $seasonal]) {
            foreach ($rows as [$key, $name, $sort]) {
                $out[] = [
                    'key'           => $key,
                    'name_es'       => $name,
                    'pack'          => $pack,
                    'seasonal'      => $seasonal,
                    'season_month'  => $seasonal ? 12 : null,
                    'free'          => in_array($key, $freeKeys, true) ? 1 : 0,
                    'sort_order'    => $sort,
                ];
            }
        }
        return $out;
    }

    /** @return list<array> */
    public static function all(): array
    {
        return self::fetchAll(
            'SELECT emote_key AS `key`, name_es, pack, seasonal, season_month, price_cents, free, sort_order, glb_path, thumb_path
             FROM pet_emotes ORDER BY sort_order ASC, name_es ASC'
        );
    }

    public static function find(string $key): ?array
    {
        $key = trim($key);
        if ($key === '') {
            return null;
        }
        return self::fetchOne(
            'SELECT emote_key AS `key`, name_es, pack, seasonal, season_month, price_cents, free, sort_order, glb_path, thumb_path
             FROM pet_emotes WHERE emote_key = ? LIMIT 1',
            [$key]
        );
    }

    /** @return array<string, true> */
    public static function ownedKeys(int $userId): array
    {
        $rows = self::fetchAll('SELECT emote_key FROM pet_emote_unlocks WHERE user_id = ?', [$userId]);
        $out = [];
        foreach ($rows as $r) {
            $out[(string) $r['emote_key']] = true;
        }
        return $out;
    }

    public static function owns(int $userId, string $key): bool
    {
        return (bool) self::fetchValue(
            'SELECT 1 FROM pet_emote_unlocks WHERE user_id = ? AND emote_key = ? LIMIT 1',
            [$userId, $key]
        );
    }

    public static function unlock(int $userId, string $key, int $priceCents): void
    {
        self::execute(
            'INSERT INTO pet_emote_unlocks (user_id, emote_key, price_cents, created_at) VALUES (?, ?, ?, NOW())
             ON DUPLICATE KEY UPDATE price_cents = price_cents',
            [$userId, $key, $priceCents]
        );
    }

    public static function seedIfEmpty(): int
    {
        $n = (int) self::fetchValue('SELECT COUNT(*) FROM pet_emotes');
        if ($n > 0) {
            return 0;
        }
        $inserted = 0;
        foreach (self::catalogSeed() as $row) {
            $key = $row['key'];
            $glb = 'assets/pets/emotes/' . $key . '.glb';
            $thumb = 'assets/pets/emotes/thumbs/' . $key . '.webp';
            self::execute(
                'INSERT INTO pet_emotes (emote_key, name_es, pack, seasonal, season_month, price_cents, free, sort_order, glb_path, thumb_path)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [
                    $key,
                    $row['name_es'],
                    $row['pack'],
                    (int) $row['seasonal'],
                    $row['season_month'],
                    (int) $row['free'] === 1 ? 0 : self::PRICE_CENTS,
                    (int) $row['free'],
                    (int) $row['sort_order'],
                    $glb,
                    $thumb,
                ]
            );
            $inserted++;
        }
        return $inserted;
    }
}