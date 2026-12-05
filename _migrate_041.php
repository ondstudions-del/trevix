<?php
declare(strict_types=1);

$token = 'cl041-' . hash('sha256', 'trevix-profile-photos-041');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit('missing');
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');

$sql = (string) file_get_contents(__DIR__ . '/database/migrations/041_profile_photos.sql');
$parts = array_filter(array_map('trim', preg_split('/;\s*\n/', $sql) ?: []));
$already = [1060, 1061, 1050, 1826];

try {
    $pdo = Database::connection();
    $out = [];
    foreach ($parts as $i => $statement) {
        if ($statement === '') {
            continue;
        }
        $label = '#' . ($i + 1);
        try {
            $pdo->exec($statement);
            $out[] = "OK $label";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            $out[] = (in_array($code, $already, true) ? 'SKIP (ya aplicado)' : 'FAIL ' . $code) . " $label: " . $e->getMessage();
        }
    }
    @unlink(__FILE__);
    echo implode("\n", $out) . "\nDONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}