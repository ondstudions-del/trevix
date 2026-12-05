<?php
declare(strict_types=1);

namespace Trevix\Services;

/**
 * Texto que IX usa como base de conocimiento (funciones, políticas, privacidad y normas).
 * Se cargan varios archivos Markdown en app/Data/ en el orden indicado.
 */
final class IxKnowledge
{
    /** @var list<string> rutas relativas a BASE_PATH */
    private const FILES = [
        '/app/Data/ix-conocimiento.md',
        '/app/Data/ix-politicas.md',
    ];

    private const MAX_CHARS = 120_000;

    private static ?string $cache = null;

    public static function text(): string
    {
        if (self::$cache !== null) {
            return self::$cache;
        }
        $parts = [];
        foreach (self::FILES as $rel) {
            $path = BASE_PATH . $rel;
            if (!is_file($path)) {
                continue;
            }
            $chunk = trim((string) file_get_contents($path));
            if ($chunk !== '') {
                $parts[] = $chunk;
            }
        }
        $out = $parts !== [] ? implode("\n\n---\n\n", $parts) : '';
        if (mb_strlen($out) > self::MAX_CHARS) {
            $out = rtrim(mb_substr($out, 0, self::MAX_CHARS - 1)) . '…';
        }
        self::$cache = $out !== '' ? $out : 'No hay base de conocimiento cargada en el servidor.';
        return self::$cache;
    }
}