<?php
declare(strict_types=1);

$token = 'cl057-' . hash('sha256', 'trevix-community-types-listings-057');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = file_get_contents(__DIR__ . '/database/migrations/057_community_types_listings.sql');
if ($sql === false || trim($sql) === '') {
    $sql = <<<'SQL'
ALTER TABLE communities
    ADD COLUMN kind ENUM('club', 'sales') NOT NULL DEFAULT 'club' AFTER category,
    ADD COLUMN location_city VARCHAR(80) NULL DEFAULT NULL AFTER location,
    ADD COLUMN location_region VARCHAR(80) NULL DEFAULT NULL AFTER location_city,
    ADD COLUMN location_lat DECIMAL(8, 5) NULL DEFAULT NULL AFTER location_region,
    ADD COLUMN location_lng DECIMAL(8, 5) NULL DEFAULT NULL AFTER location_lat,
    ADD KEY idx_communities_kind (kind, status, visibility),
    ADD KEY idx_communities_geo (location_lat, location_lng);

CREATE TABLE IF NOT EXISTS post_listings (
    post_id           BIGINT UNSIGNED NOT NULL,
    title             VARCHAR(120)    NOT NULL,
    product_category  VARCHAR(40)     NOT NULL,
    price_cents       INT UNSIGNED    NOT NULL,
    currency          CHAR(3)         NOT NULL DEFAULT 'COP',
    contact_type      ENUM('whatsapp', 'message', 'phone', 'other') NOT NULL DEFAULT 'message',
    contact_value     VARCHAR(120)    NULL,
    location_name     VARCHAR(120)    NULL,
    location_lat      DECIMAL(8, 5)   NULL,
    location_lng      DECIMAL(8, 5)   NULL,
    created_at        DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at        DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (post_id),
    KEY idx_listings_category (product_category, post_id),
    KEY idx_listings_price (price_cents),
    CONSTRAINT fk_post_listings_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS comment_translations (
    comment_id   BIGINT UNSIGNED NOT NULL,
    target_lang  CHAR(5)         NOT NULL,
    source_lang  VARCHAR(8)      NULL,
    source_hash  CHAR(40)        NOT NULL,
    body         TEXT            NOT NULL,
    created_at   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (comment_id, target_lang),
    KEY idx_comment_translations_hash (comment_id, source_hash),
    CONSTRAINT fk_comment_translations_comment FOREIGN KEY (comment_id) REFERENCES comments (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
SQL;
}

try {
    Database::connection()->exec($sql);
    echo "057 OK\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage();
}