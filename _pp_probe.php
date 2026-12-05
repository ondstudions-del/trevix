<?php
declare(strict_types=1);
header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');
$expected = 'cl-paypal-' . hash('sha256', 'trevix-paypal-diag-v6');
$got = (string) ($_GET['t'] ?? '');
echo "expected=$expected\n";
echo 'got=' . $got . "\n";
echo 'got_len=' . strlen($got) . "\n";
echo 'eq=' . (hash_equals($expected, $got) ? '1' : '0') . "\n";
echo 'qs=' . (string) ($_SERVER['QUERY_STRING'] ?? '') . "\n";
echo 'file_ok=1' . "\n";
