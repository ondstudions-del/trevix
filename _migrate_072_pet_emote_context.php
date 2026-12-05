<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl072-pet-emote-ctx-a1b2c3d4e5f6789012345678901234567890abcd') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    Database::connection()->exec(
        "ALTER TABLE messages
            MODIFY COLUMN context ENUM('story_reaction', 'note_reply', 'gift', 'gift_thanks', 'pet_emote') NULL
            COMMENT 'Reacción a historia, nota, regalo, agradecimiento de regalo o emote de mascota 3D'"
    );
    echo "OK messages.context pet_emote (072)\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}