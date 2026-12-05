<?php
declare(strict_types=1);

$token = 'cl062-' . hash('sha256', 'trevix-verification-062');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = file_get_contents(__DIR__ . '/database/migrations/062_verification_invites_paid.sql');
if ($sql === false || trim($sql) === '') {
    http_response_code(500);
    echo "062 missing SQL\n";
    exit;
}

try {
    foreach (array_filter(array_map('trim', preg_split('/;\s*\n/', $sql))) as $stmt) {
        if ($stmt === '') {
            continue;
        }
        $lines = preg_split('/\R/', $stmt) ?: [];
        $kept = [];
        foreach ($lines as $line) {
            if (trim($line) === '' && $kept === []) {
                continue;
            }
            if (str_starts_with(ltrim($line), '--') && $kept === []) {
                continue;
            }
            $kept[] = $line;
        }
        $stmt = trim(implode("\n", $kept));
        if ($stmt === '') {
            continue;
        }
        try {
            Database::connection()->exec($stmt);
        } catch (Throwable $e) {
            $msg = $e->getMessage();
            if (str_contains($msg, 'Duplicate column') || str_contains($msg, 'already exists')) {
                echo "062 skip: $msg\n";
                continue;
            }
            throw $e;
        }
        echo "OK: " . substr(str_replace("\n", ' ', $stmt), 0, 80) . "…\n";
    }
    echo "062 OK\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo '062 FAIL: ' . $e->getMessage();
}