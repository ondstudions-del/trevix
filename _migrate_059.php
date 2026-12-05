<?php
declare(strict_types=1);

$token = 'cl059-' . hash('sha256', 'trevix-ond-ads-cta-059');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = file_get_contents(__DIR__ . '/database/migrations/059_ond_ads_cta_target.sql');
if ($sql === false || trim($sql) === '') {
    $sql = <<<'SQL'
ALTER TABLE ad_campaigns
    MODIFY cta ENUM('learn_more', 'shop', 'visit', 'sign_up', 'contact', 'subscribe') NULL,
    ADD COLUMN cta_target VARCHAR(80) NULL AFTER cta;
SQL;
}

try {
    foreach (array_filter(array_map('trim', preg_split('/;\s*\n/', $sql))) as $stmt) {
        if ($stmt !== '') {
            Database::connection()->exec($stmt);
        }
    }
    echo "059 OK\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo '058 FAIL: ' . $e->getMessage();
}