<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Core\Database;
use Trevix\Models\E2ee;

/**
 * Copia de la clave de los chats en el servidor, para que cualquier teléfono con la sesión abierta lea los chats sin
 * PIN ni contraseña, y para que los avisos muestren el mensaje. La semilla X25519 se guarda cifrada con AES-256-GCM
 * con una clave derivada del secreto de config/e2ee.credentials.php (solo en el servidor, nunca en el repositorio).
 * Sin ese secreto todo esto se desactiva y los chats siguen como antes.
 *
 * Mismo esquema que la app (mobile/lib/core/e2ee.dart): HKDF-SHA256 con sal de 32 ceros y AES-256-GCM.
 */
final class E2eeEscrow
{
    /** @var array<string, string|null> claves de época ya abiertas durante esta petición */
    private static array $chatKeys = [];
    /** @var array<int, string|null> */
    private static array $seeds = [];
    /** @var array<string, string|null> */
    private static array $seedKeys = [];

    private static function secret(): ?string
    {
        $raw = base64_decode((string) Config::get('e2ee.escrow_key', ''), true);
        return $raw !== false && strlen($raw) >= 32 ? $raw : null;
    }

    public static function enabled(): bool
    {
        return self::secret() !== null && function_exists('openssl_pkey_derive');
    }

    private static function boxKey(int $uid): string
    {
        return hash_hkdf('sha256', (string) self::secret(), 32, 'trevix-escrow:' . $uid);
    }

    private static function pem(string $raw, bool $private): string
    {
        $der = $private
            ? hex2bin('302e020100300506032b656e04220420') . $raw
            : hex2bin('302a300506032b656e032100') . $raw;
        $label = $private ? 'PRIVATE KEY' : 'PUBLIC KEY';
        return "-----BEGIN $label-----\n" . chunk_split(base64_encode($der), 64, "\n") . "-----END $label-----\n";
    }

    /** X25519(privada, pública) con OpenSSL (el hosting no tiene sodium). */
    private static function ecdh(string $seed, string $public): ?string
    {
        $mine = openssl_pkey_get_private(self::pem($seed, true));
        $theirs = openssl_pkey_get_public(self::pem($public, false));
        if ($mine === false || $theirs === false) {
            return null;
        }
        $shared = openssl_pkey_derive($theirs, $mine, 32);
        return is_string($shared) && strlen($shared) === 32 ? $shared : null;
    }

    private static function publicOf(string $seed): ?string
    {
        $key = openssl_pkey_get_private(self::pem($seed, true));
        $details = $key !== false ? openssl_pkey_get_details($key) : false;
        if (!is_array($details) || !isset($details['key'])) {
            return null;
        }
        $der = base64_decode((string) preg_replace('/-----[^-]+-----|\s+/', '', (string) $details['key']), true);
        return $der !== false && strlen($der) >= 32 ? substr($der, -32) : null;
    }

    private static function seal(string $clear, string $key): string
    {
        $nonce = random_bytes(12);
        $tag = '';
        $box = (string) openssl_encrypt($clear, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $nonce, $tag, '', 16);
        return base64_encode($nonce . $box . $tag);
    }

    /** nonce(12) ‖ cifrado ‖ etiqueta(16), como SecretBox.concatenation() en la app. */
    private static function open(string $raw, string $key, string $aad = ''): ?string
    {
        if (strlen($raw) < 28) {
            return null;
        }
        $clear = openssl_decrypt(substr($raw, 12, -16), 'aes-256-gcm', $key, OPENSSL_RAW_DATA, substr($raw, 0, 12), substr($raw, -16), $aad);
        return $clear === false ? null : $clear;
    }

    /** PUT me/keys/escrow: guarda la semilla si corresponde a la clave pública vigente de la cuenta. */
    public static function store(int $uid, string $seedB64): array
    {
        if (!self::enabled()) {
            throw new ActionError('La copia de la clave no está disponible.', 503);
        }
        $key = E2ee::keyOf($uid);
        $seed = base64_decode(trim($seedB64), true);
        if ($key === null || $seed === false || strlen($seed) !== 32) {
            throw ActionError::field('seed', 'Los datos del cifrado no son válidos.');
        }
        $public = self::publicOf($seed);
        if ($public === null || !hash_equals((string) base64_decode((string) $key['public_key'], true), $public)) {
            throw ActionError::field('seed', 'La clave no corresponde a esta cuenta.', 409);
        }
        E2ee::saveEscrow($uid, (int) $key['key_id'], self::seal($seed, self::boxKey($uid)));
        self::$seeds[$uid] = $seed;
        self::$seedKeys[$uid . ':' . (int) $key['key_id']] = $seed;
        return ['ok' => true, 'key_id' => (int) $key['key_id']];
    }

    /** Semilla de una clave concreta (la vigente o una anterior guardada en el historial). */
    public static function seedFor(int $uid, int $keyId): ?string
    {
        $cacheKey = $uid . ':' . $keyId;
        if (array_key_exists($cacheKey, self::$seedKeys)) {
            return self::$seedKeys[$cacheKey];
        }
        $seed = null;
        if (self::enabled() && $keyId > 0) {
            $row = E2ee::escrowKey($uid, $keyId);
            if ($row === null) {
                $current = E2ee::escrowOf($uid);
                if ($current !== null && (int) $current['key_id'] === $keyId) {
                    $row = $current;
                }
            }
            if ($row !== null) {
                $raw = base64_decode((string) $row['blob_data'], true);
                $seed = $raw !== false ? self::open($raw, self::boxKey($uid)) : null;
                if ($seed !== null && strlen($seed) !== 32) {
                    $seed = null;
                }
            }
            if ($seed === null) {
                $key = E2ee::keyOf($uid);
                if ($key !== null && (int) $key['key_id'] === $keyId) {
                    $seed = self::seedOf($uid);
                }
            }
        }
        return self::$seedKeys[$cacheKey] = $seed;
    }

    /** Semilla vigente de la cuenta (null si no hay copia o la cuenta cambió de clave después). */
    public static function seedOf(int $uid): ?string
    {
        if (array_key_exists($uid, self::$seeds)) {
            return self::$seeds[$uid];
        }
        $seed = null;
        if (self::enabled()) {
            $key = E2ee::keyOf($uid);
            $row = E2ee::escrowOf($uid);
            if ($key !== null && $row !== null && (int) $row['key_id'] === (int) $key['key_id']) {
                $raw = base64_decode((string) $row['blob_data'], true);
                $seed = $raw !== false ? self::open($raw, self::boxKey($uid)) : null;
                if ($seed !== null && strlen($seed) !== 32) {
                    $seed = null;
                }
            }
        }
        return self::$seeds[$uid] = $seed;
    }

    public static function has(int $uid): bool
    {
        return self::seedOf($uid) !== null;
    }

    /** GET me/keys/escrow */
    public static function fetch(int $uid): array
    {
        $key = E2ee::keyOf($uid);
        $seed = self::seedOf($uid);
        if ($key === null || $seed === null) {
            throw new ActionError('No hay copia de la clave de los chats.', 404);
        }
        return ['key_id' => (int) $key['key_id'], 'public_key' => (string) $key['public_key'], 'seed' => base64_encode($seed)];
    }

    /** Abre la clave de la época envuelta para $recipientId, con la semilla de la clave que usó esa envoltura. */
    private static function unwrap(string $seed, array $wrap, int $conversationId, int $epoch, int $recipientId): ?string
    {
        $raw = base64_decode((string) $wrap['wrapped'], true);
        $wrapper = base64_decode((string) $wrap['wrapper_public'], true);
        if ($raw === false || $wrapper === false || strlen($raw) < 60 || strlen($wrapper) !== 32) {
            return null;
        }
        $s1 = self::ecdh($seed, substr($raw, 0, 32));
        $s2 = self::ecdh($seed, $wrapper);
        if ($s1 === null || $s2 === null) {
            return null;
        }
        $info = "trevix-wrap:$conversationId:$epoch:$recipientId";
        $k = hash_hkdf('sha256', $s1 . $s2, 32, $info, str_repeat("\0", 32));
        $chat = self::open(substr($raw, 32), $k, $info);
        return $chat !== null && strlen($chat) === 32 ? $chat : null;
    }

    private static function chatKey(int $uid, int $conversationId, int $epoch): ?string
    {
        $cacheKey = "$conversationId:$epoch";
        if (array_key_exists($cacheKey, self::$chatKeys)) {
            return self::$chatKeys[$cacheKey];
        }
        $result = null;
        $wrap = E2ee::wrapFor($conversationId, $epoch, $uid);
        if ($wrap !== null) {
            $seed = self::seedFor($uid, (int) $wrap['user_key_id']);
            if ($seed !== null) {
                $result = self::unwrap($seed, $wrap, $conversationId, $epoch, $uid);
            }
        }
        // Si quien mira ya no tiene la clave de esa época, basta con la copia de otro participante.
        if ($result === null) {
            foreach (E2ee::wrapsOfEpoch($conversationId, $epoch) as $peer) {
                $peerId = (int) $peer['user_id'];
                if ($peerId === $uid) {
                    continue;
                }
                $seed = self::seedFor($peerId, (int) $peer['user_key_id']);
                if ($seed === null) {
                    continue;
                }
                $result = self::unwrap($seed, $peer, $conversationId, $epoch, $peerId);
                if ($result !== null) {
                    break;
                }
            }
        }
        // Un participante que todavía tenía la clave de esa época la dejó guardada al abrir el chat.
        if ($result === null) {
            $result = self::storedEpochKey($conversationId, $epoch);
        }
        return self::$chatKeys[$cacheKey] = $result;
    }

    /**
     * Guarda la clave de una época si abre un mensaje de ese chat. La sube la app de quien todavía puede descifrarla.
     */
    public static function keepEpochKey(int $uid, int $conversationId, int $epoch, string $keyB64): void
    {
        if (!self::enabled()) {
            throw new ActionError('La copia de la clave no está disponible.', 503);
        }
        $key = base64_decode(trim($keyB64), true);
        if ($key === false || strlen($key) !== 32 || $epoch < 1) {
            throw ActionError::field('key', 'La clave del chat no es válida.');
        }
        $row = Database::connection()->prepare(
            'SELECT sender_id, body FROM messages
             WHERE conversation_id = ? AND e2ee_epoch = ? AND deleted_at IS NULL AND body IS NOT NULL AND body <> \'\'
             ORDER BY id DESC LIMIT 1'
        );
        $row->execute([$conversationId, $epoch]);
        $sample = $row->fetch();
        if (!is_array($sample)) {
            throw new ActionError('Todavía no hay un mensaje de esa época.', 409);
        }
        $raw = base64_decode((string) $sample['body'], true);
        $clear = $raw !== false ? self::open($raw, $key, 'msg:' . $conversationId . ':' . $epoch . ':' . (int) $sample['sender_id']) : null;
        $json = $clear !== null ? json_decode($clear, true) : null;
        if (!is_array($json)) {
            throw ActionError::field('key', 'La clave no abre los mensajes de este chat.', 409);
        }
        Database::connection()->prepare(
            'INSERT INTO e2ee_epoch_keys (conversation_id, epoch, blob_data) VALUES (?, ?, ?)
             ON DUPLICATE KEY UPDATE blob_data = VALUES(blob_data)'
        )->execute([$conversationId, $epoch, self::seal($key, self::epochBoxKey($conversationId, $epoch))]);
        self::$chatKeys[$conversationId . ':' . $epoch] = $key;
    }

    private static function epochBoxKey(int $conversationId, int $epoch): string
    {
        return hash_hkdf('sha256', (string) self::secret(), 32, 'trevix-epoch:' . $conversationId . ':' . $epoch);
    }

    private static function storedEpochKey(int $conversationId, int $epoch): ?string
    {
        if (!self::enabled()) {
            return null;
        }
        try {
            $stmt = Database::connection()->prepare(
                'SELECT blob_data FROM e2ee_epoch_keys WHERE conversation_id = ? AND epoch = ? LIMIT 1'
            );
            $stmt->execute([$conversationId, $epoch]);
            $blob = $stmt->fetchColumn();
        } catch (\Throwable) {
            return null;
        }
        if (!is_string($blob) || $blob === '') {
            return null;
        }
        $raw = base64_decode($blob, true);
        $key = $raw !== false ? self::open($raw, self::epochBoxKey($conversationId, $epoch)) : null;
        return $key !== null && strlen($key) === 32 ? $key : null;
    }

    /** Contenido ya abierto de un mensaje cifrado, o null. Las de visualización única no se abren aquí. */
    public static function opened(int $uid, array $m): ?array
    {
        if (($m['e2ee_epoch'] ?? null) === null || ($m['deleted_at'] ?? null) !== null || !empty($m['view_once']) || !self::enabled()) {
            return null;
        }
        $senderId = (int) ($m['sender_id'] ?? 0);
        $cipher = (string) ($m['body'] ?? '');
        if ($senderId < 1 || $cipher === '') {
            return null;
        }
        try {
            return self::payload($uid, (int) $m['conversation_id'], (int) $m['e2ee_epoch'], $senderId, $cipher);
        } catch (\Throwable) {
            return null;
        }
    }

    /**
     * Prepara mensajes cifrados para la web: texto, GIF, ubicación y el archivo ya descifrable
     * en api/messages.php?action=open. Si no se puede abrir, deja el mensaje marcado.
     *
     * @param list<array> $messages
     * @return list<array>
     */
    public static function revealForWeb(array $messages, int $uid): array
    {
        foreach ($messages as &$m) {
            if (($m['e2ee_epoch'] ?? null) === null || ($m['deleted_at'] ?? null) !== null) {
                continue;
            }
            $opened = self::opened($uid, $m);
            if ($opened === null) {
                $m['opened'] = null;
                continue;
            }
            $m['opened'] = $opened;
            $m['body'] = (string) ($opened['b'] ?? '');
            $type = (string) ($opened['t'] ?? 'text');
            if ($type === 'gif' && is_array($opened['g'] ?? null)) {
                $g = $opened['g'];
                $m['gif'] = [
                    'id'     => (string) ($g['id'] ?? ''),
                    'kind'   => (($g['kind'] ?? '') === 'sticker') ? 'sticker' : 'gif',
                    'url'    => (string) ($g['url'] ?? ''),
                    'width'  => (int) ($g['w'] ?? $g['width'] ?? 0),
                    'height' => (int) ($g['h'] ?? $g['height'] ?? 0),
                    'title'  => (string) ($g['title'] ?? ''),
                ];
            }
            if ($type === 'location' && is_array($opened['l'] ?? null)) {
                $m['location_lat'] = $opened['l']['lat'] ?? null;
                $m['location_lng'] = $opened['l']['lng'] ?? null;
                $m['location_name'] = $opened['l']['name'] ?? null;
            }
            $file = is_array($opened['f'] ?? null) ? $opened['f'] : null;
            if ($file !== null && !empty($m['media_path']) && ($m['media_cleared_at'] ?? null) === null) {
                $m['opened_media'] = url('api/messages.php', ['action' => 'open', 'id' => (int) $m['id']]);
                $m['media_mime'] = (string) ($file['m'] ?? $m['media_mime'] ?? 'application/octet-stream');
                if (isset($file['d'])) {
                    $m['media_duration'] = (int) $file['d'];
                }
                if (isset($file['w'])) {
                    $m['media_width'] = (int) $file['w'];
                }
                if (isset($file['h'])) {
                    $m['media_height'] = (int) $file['h'];
                }
            }
        }
        unset($m);
        return $messages;
    }

    /**
     * Descifra el archivo de un mensaje ya abierto. @return array{path:string, mime:string, temp:bool}|null
     */
    public static function openMedia(int $uid, array $m): ?array
    {
        $opened = self::opened($uid, $m);
        $file = is_array($opened['f'] ?? null) ? $opened['f'] : null;
        $key = is_string($file['k'] ?? null) ? (string) $file['k'] : '';
        $path = (string) ($m['media_path'] ?? '');
        if ($key === '' || $path === '' || !is_file(BASE_PATH . '/' . $path)) {
            return null;
        }
        $clear = self::decryptFile(BASE_PATH . '/' . $path, $key, !empty($file['c']));
        if ($clear === null) {
            return null;
        }
        return [
            'path' => $clear,
            'mime' => (string) ($file['m'] ?? 'application/octet-stream'),
            'temp' => true,
        ];
    }

    private static function decryptFile(string $path, string $keyB64, bool $chunked): ?string
    {
        $key = base64_decode($keyB64, true);
        if ($key === false || strlen($key) !== 32) {
            return null;
        }
        $in = fopen($path, 'rb');
        if ($in === false) {
            return null;
        }
        $magic = fread($in, 4);
        $chunked = $chunked || $magic === 'TXC1';
        rewind($in);
        $outPath = tempnam(sys_get_temp_dir(), 'txo');
        if ($outPath === false) {
            fclose($in);
            return null;
        }
        $out = fopen($outPath, 'wb');
        if ($out === false) {
            fclose($in);
            @unlink($outPath);
            return null;
        }
        $ok = $chunked ? self::decryptChunked($in, $out, $key) : self::decryptWhole($in, $out, $key);
        fclose($in);
        fclose($out);
        if (!$ok) {
            @unlink($outPath);
            return null;
        }
        return $outPath;
    }

    /** @param resource $in @param resource $out */
    private static function decryptWhole($in, $out, string $key): bool
    {
        $raw = stream_get_contents($in);
        if ($raw === false) {
            return false;
        }
        $clear = self::open($raw, $key);
        if ($clear === null) {
            return false;
        }
        fwrite($out, $clear);
        return true;
    }

    /** @param resource $in @param resource $out */
    private static function decryptChunked($in, $out, string $key): bool
    {
        $header = fread($in, 20);
        if ($header === false || strlen($header) < 20 || substr($header, 0, 4) !== 'TXC1') {
            return false;
        }
        $size = unpack('N', substr($header, 4, 4))[1];
        $nonce = substr($header, 8, 12);
        if ($size < 1) {
            return false;
        }
        $stat = fstat($in);
        $total = (int) ($stat['size'] ?? 0);
        $pos = 20;
        $i = 0;
        while ($pos < $total) {
            $take = min($size + 16, $total - $pos);
            $part = fread($in, $take);
            if ($part === false || strlen($part) < 17) {
                return false;
            }
            $pos += strlen($part);
            $last = $pos >= $total;
            $chunkNonce = $nonce;
            $chunkNonce[8] = $chunkNonce[8] ^ chr(($i >> 24) & 0xff);
            $chunkNonce[9] = $chunkNonce[9] ^ chr(($i >> 16) & 0xff);
            $chunkNonce[10] = $chunkNonce[10] ^ chr(($i >> 8) & 0xff);
            $chunkNonce[11] = $chunkNonce[11] ^ chr($i & 0xff);
            $aad = pack('N', $i) . ($last ? "\1" : "\0");
            $clear = openssl_decrypt(substr($part, 0, -16), 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $chunkNonce, substr($part, -16), $aad);
            if ($clear === false) {
                return false;
            }
            fwrite($out, $clear);
            $i++;
        }
        return true;
    }

    /** Contenido de un mensaje cifrado para $uid (null si no hay copia de su clave o no se pudo abrir). */
    public static function payload(int $uid, int $conversationId, int $epoch, int $senderId, string $ciphertext): ?array
    {
        $key = self::chatKey($uid, $conversationId, $epoch);
        $raw = base64_decode($ciphertext, true);
        if ($key === null || $raw === false) {
            return null;
        }
        $clear = self::open($raw, $key, "msg:$conversationId:$epoch:$senderId");
        $json = $clear !== null ? json_decode($clear, true) : null;
        return is_array($json) ? $json : null;
    }

    /** Resumen en una línea, como E2eePayload.summary en la app. */
    public static function summary(array $p): string
    {
        $body = trim((string) preg_replace('/\s+/u', ' ', (string) ($p['b'] ?? '')));
        $body = mb_strimwidth($body, 0, 100, '…');
        return match ((string) ($p['t'] ?? 'text')) {
            'image'    => '📷 ' . ($body !== '' ? $body : t('Foto')),
            'video'    => '🎥 ' . ($body !== '' ? $body : t('Video')),
            'voice'    => '🎤 ' . t('Nota de voz'),
            'gif'      => (($p['g']['kind'] ?? null) === 'sticker') ? t('Sticker') : 'GIF',
            'location' => '📍 ' . t('Ubicación'),
            'post'     => $body !== '' ? $body : t('Publicación compartida'),
            default    => $body,
        };
    }

    /** Resumen de un mensaje cifrado leído por $uid, o null. */
    public static function summaryFor(int $uid, array $m, int $senderId): ?string
    {
        if (($m['e2ee_epoch'] ?? null) === null || !self::enabled()) {
            return null;
        }
        try {
            $p = self::payload($uid, (int) $m['conversation_id'], (int) $m['e2ee_epoch'], $senderId, (string) $m['body']);
        } catch (\Throwable) {
            return null;
        }
        $text = $p !== null ? self::summary($p) : '';
        return $text !== '' ? $text : null;
    }
}
