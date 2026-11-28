<?php
declare(strict_types=1);

/**
 * OBS / LiveKit Ingress — parche en producción (sin depender de GitHub).
 */
$token = 'cl062-' . hash('sha256', 'trevix-obs-ingress-fix-062');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$path = __DIR__ . '/app/Services/LiveKitIngress.php';
if (!is_file($path)) {
    echo "FAIL: falta LiveKitIngress.php\n";
    exit;
}

$before = (string) file_get_contents($path);
$c = $before;
$changes = 0;

if (str_contains($c, " ? ['roomName' => \$roomName] : [];")) {
    $c = str_replace(
        " ? ['roomName' => \$roomName] : [];",
        " ? ['roomName' => \$roomName] : new \\stdClass();",
        $c,
        $count,
    );
    $changes += $count;
}

if (str_contains($c, 'private static function postTwirp(array $creds, string $path, string $bearer, array $body)')) {
    $c = str_replace(
        'private static function postTwirp(array $creds, string $path, string $bearer, array $body)',
        'private static function postTwirp(array $creds, string $path, string $bearer, array|\\stdClass $body)',
        $c,
        $count,
    );
    $changes += $count;
}

$needle = <<<'PHP'
        self::purgeKnownIngressIds();
        foreach (self::listIngress(null) as $row) {
            $room = strtolower((string) ($row['roomName'] ?? $row['room_name'] ?? ''));
            if (self::isTrevixOrphanRoom($room)) {
                $id = (string) ($row['ingressId'] ?? $row['ingress_id'] ?? '');
                if ($id !== '') {
                    self::delete($id);
                }
            }
        }
        try {
PHP;
$replacement = <<<'PHP'
        self::purgeKnownIngressIds();
        try {
PHP;
if (str_contains($c, $needle)) {
    $c = str_replace($needle, $replacement, $c, $count);
    $changes += $count;
}

$needle2 = <<<'PHP'
    public static function purgeAllTrevixIngress(): void
    {
        self::purgeKnownIngressIds();
        foreach (self::listIngress(null) as $row) {
            $name = strtolower((string) ($row['name'] ?? ''));
            $room = strtolower((string) ($row['roomName'] ?? $row['room_name'] ?? ''));
            if (str_starts_with($name, 'trevix-') || str_starts_with($room, 'trevix-')) {
                $id = (string) ($row['ingressId'] ?? $row['ingress_id'] ?? '');
                if ($id !== '') {
                    self::delete($id);
                }
            }
        }
    }
PHP;
$replacement2 = <<<'PHP'
    public static function purgeAllTrevixIngress(): void
    {
        self::purgeKnownIngressIds();
    }
PHP;
if (str_contains($c, $needle2)) {
    $c = str_replace($needle2, $replacement2, $c, $count);
    $changes += $count;
}

$needle3 = <<<'PHP'
            self::purgeAllTrevixIngress();
            return self::createRtmp($roomName);
PHP;
$replacement3 = <<<'PHP'
            self::purgeKnownIngressIds();
            return self::createRtmp($roomName);
PHP;
if (str_contains($c, $needle3)) {
    $c = str_replace($needle3, $replacement3, $c, $count);
    $changes += $count;
}

if ($c === $before) {
    if (str_contains($c, 'new \\stdClass()') && !str_contains($c, 'listIngress(null)')) {
        echo "OK: ya estaba parcheado (" . strlen($c) . " bytes)\n";
        exit;
    }
    echo "FAIL: no se aplicó ningún cambio (revisar archivo en servidor)\n";
    exit;
}

if (file_put_contents($path, $c) === false) {
    echo "FAIL: escritura\n";
    exit;
}

echo "OK LiveKitIngress parcheado ($changes sustituciones, " . strlen($c) . " bytes)\n";
echo "App: LIVE → OBS → Reintentar.\n";