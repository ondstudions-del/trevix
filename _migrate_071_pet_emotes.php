<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;
use Trevix\Models\PetEmote;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl071-pet-emotes-9a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f8a9b0') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    $pdo = Database::connection();
    $statements = [
        "CREATE TABLE IF NOT EXISTS pet_emotes (
    emote_key      VARCHAR(48)  NOT NULL PRIMARY KEY,
    name_es        VARCHAR(80)  NOT NULL,
    pack           VARCHAR(32)  NOT NULL,
    seasonal       TINYINT(1)   NOT NULL DEFAULT 0,
    season_month   TINYINT UNSIGNED NULL,
    price_cents    INT UNSIGNED NOT NULL DEFAULT 50,
    free           TINYINT(1)   NOT NULL DEFAULT 0,
    sort_order     INT UNSIGNED NOT NULL DEFAULT 0,
    glb_path       VARCHAR(255) NOT NULL,
    thumb_path     VARCHAR(255) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
        "CREATE TABLE IF NOT EXISTS pet_emote_unlocks (
    user_id      BIGINT UNSIGNED NOT NULL,
    emote_key    VARCHAR(48)     NOT NULL,
    price_cents  INT UNSIGNED    NOT NULL DEFAULT 0,
    created_at   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, emote_key),
    KEY idx_pet_emote_unlocks_key (emote_key),
    CONSTRAINT fk_pet_emote_unlocks_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
        "ALTER TABLE wallet_transactions
    MODIFY COLUMN type ENUM(
        'topup', 'subscription', 'earning', 'withdrawal', 'withdrawal_refund', 'adjustment',
        'gift_purchase', 'gift_received', 'ad_payment', 'ad_refund', 'subscription_refund',
        'pet_emote_unlock'
    ) NOT NULL",
        "ALTER TABLE messages
            MODIFY COLUMN context ENUM('story_reaction', 'note_reply', 'gift', 'gift_thanks', 'pet_emote') NULL",
    ];
    foreach ($statements as $stmt) {
        $pdo->exec($stmt);
    }
    $seeded = PetEmote::seedIfEmpty();
    echo "OK pet emotes migration 071 (seeded $seeded)\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}