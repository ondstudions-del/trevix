<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Api\Present;
use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Models\Conversation;
use Trevix\Models\ConversationPet;
use Trevix\Models\Message;
use Trevix\Models\PetEmote;
use Trevix\Models\RateLimit;
use Trevix\Models\Wallet;
use Trevix\Services\Guard;

/** Catálogo, desbloqueo y envío de emotes 3D con mascota activa. */
final class PetEmoteService
{
    public const ASSET_VERSION = 1;

    public static function staffUnlimited(?array $user): bool
    {
        return $user !== null && Auth::hasRole('moderator', $user);
    }

    public static function catalog(int $userId, ?array $user): array
    {
        PetEmote::seedIfEmpty();
        $staff = self::staffUnlimited($user);
        $owned = PetEmote::ownedKeys($userId);
        $items = [];
        foreach (PetEmote::all() as $row) {
            $key = (string) $row['key'];
            $isFree = (int) ($row['free'] ?? 0) === 1;
            $has = $isFree || $staff || isset($owned[$key]);
            $items[] = [
                'key'           => $key,
                'name'          => t((string) $row['name_es']),
                'pack'          => (string) $row['pack'],
                'seasonal'      => (int) ($row['seasonal'] ?? 0) === 1,
                'season_month'  => $row['season_month'] !== null ? (int) $row['season_month'] : null,
                'price_cents'   => (int) ($row['price_cents'] ?? 0),
                'free'          => $isFree,
                'owned'         => $has,
                'can_send'      => $has,
                'glb_url'       => Present::file((string) $row['glb_path']),
                'thumb_url'     => self::thumbUrl((string) $row['thumb_path'], (string) $row['pack']),
                'sort_order'    => (int) ($row['sort_order'] ?? 0),
            ];
        }
        return [
            'version'          => self::ASSET_VERSION,
            'staff_unlimited'  => $staff,
            'price_cents'      => PetEmote::PRICE_CENTS,
            'emotes'           => $items,
        ];
    }

    public static function assetsCatalog(): array
    {
        PetEmote::seedIfEmpty();
        $out = [];
        foreach (PetEmote::all() as $row) {
            $path = dirname(__DIR__, 2) . '/' . ltrim((string) $row['glb_path'], '/');
            if (!is_file($path)) {
                continue;
            }
            $rel = (string) $row['glb_path'];
            $out[] = [
                'key'    => (string) $row['key'],
                'url'    => Present::file($rel),
                'mime'   => 'model/gltf-binary',
                'bytes'  => filesize($path),
                'sha256' => hash_file('sha256', $path),
            ];
        }
        return ['version' => self::ASSET_VERSION, 'assets' => $out];
    }

    /**
     * Envía un emote al chat (desbloqueo único si aplica).
     *
     * @return array{message: array, unlocked: bool, balance: ?array}
     */
    public static function send(array $user, int $conversationId, string $key): array
    {
        Guard::assertAllowed($user, 'messages');
        Guard::verifiedEmail($user);
        $uid = (int) $user['id'];
        $conversation = Conversation::findFor($conversationId, $uid);
        if ($conversation === null) {
            throw new ActionError('Esta conversación ya no está disponible.', 404);
        }
        if (($conversation['type'] ?? '') !== 'direct') {
            throw new ActionError('Los emotes de mascota solo están en chats directos.', 422);
        }
        $pet = ConversationPet::row($conversationId);
        if ($pet === null || ($pet['status'] ?? '') !== 'active') {
            throw new ActionError('Necesitas una mascota activa en este chat para enviar emotes.', 403);
        }
        PetEmote::seedIfEmpty();
        $emote = PetEmote::find($key);
        if ($emote === null) {
            throw new ActionError('Ese emote ya no está en el catálogo.', 404);
        }
        $rateAction = 'pet_emote_send';
        $rateKey = (string) $uid;
        $rateMsg = 'Enviaste muchos emotes seguidos. Espera {min} min.';
        try {
            Guard::rateLimit($rateAction, $rateKey, $rateMsg);
        } catch (\LogicException) {
            $rateAction = 'message_send';
            $rateKey = 'user:' . $uid;
            Guard::rateLimit($rateAction, $rateKey, $rateMsg);
        }
        RateLimit::hit($rateAction, $rateKey);

        $staff = self::staffUnlimited($user);
        $isFree = (int) ($emote['free'] ?? 0) === 1;
        $owned = $isFree || $staff || PetEmote::owns($uid, $key);
        $unlocked = false;
        $balance = null;

        $glbUrl = Present::file((string) $emote['glb_path']);
        if ($glbUrl === null || $glbUrl === '') {
            throw new ActionError('El modelo 3D de este emote no está disponible.', 503);
        }

        $partnerId = (int) ($conversation['user']['id'] ?? 0);
        if ($partnerId < 1) {
            throw new ActionError('No encontramos a la otra persona en este chat.', 422);
        }
        $price = (int) ($emote['price_cents'] ?? PetEmote::PRICE_CENTS);

        $result = \Trevix\Core\Database::transaction(static function () use ($user, $uid, $conversationId, $partnerId, $emote, $key, $owned, $staff, $isFree, $price, $glbUrl, &$unlocked, &$balance): array {
            if (!$owned) {
                $charged = WalletService::charge(
                    $user,
                    $uid,
                    $price,
                    'pet_emote_unlock',
                    ['counterpart_id' => $partnerId],
                    mb_substr((string) $emote['name_es'], 0, 255)
                );
                if ($charged['balance'] === null && !$charged['demo']) {
                    throw new ActionError(
                        t('Tu saldo no alcanza: desbloquear cuesta {price}. Recarga tu monedero.', ['price' => WalletService::money($price)]),
                        402
                    );
                }
                $balance = WalletService::amount($charged['balance'] ?? Wallet::balance($uid));
                if (!$charged['demo']) {
                    PetEmote::unlock($uid, $key, $price);
                    $unlocked = true;
                }
            }
            $name = (string) $emote['name_es'];
            $gif = [
                'gif_id'     => $key,
                'gif_kind'   => 'sticker',
                'gif_url'    => $glbUrl,
                'gif_width'  => 512,
                'gif_height' => 512,
                'gif_title'  => $name,
            ];
            $body = '🐾 ' . $name;
            [$convId, $messageId] = Conversation::send($uid, $partnerId, $conversationId, $body, null, null, null, $gif, [
                'context' => 'pet_emote',
            ]);
            PetStreakService::onMessage($convId, $uid, []);
            $row = Message::find($messageId);
            if ($row === null) {
                throw new ActionError('No se pudo crear el mensaje.', 500);
            }
            $rows = Message::withAttachments([$row], $uid);
            return $rows[0];
        });

        return [
            'message'  => $result,
            'unlocked' => $unlocked,
            'balance'  => $balance,
        ];
    }

    /** Presentación del GIF en mensajes con context «pet_emote» (URL propia, no GIPHY). */
    public static function presentGifFromRow(array $row): ?array
    {
        if (($row['context'] ?? '') !== 'pet_emote' || empty($row['gif_id']) || empty($row['gif_url'])) {
            return null;
        }
        $url = (string) $row['gif_url'];
        if (!self::allowedAssetUrl($url)) {
            return null;
        }
        return [
            'id'     => (string) $row['gif_id'],
            'kind'   => 'sticker',
            'url'    => $url,
            'width'  => (int) ($row['gif_width'] ?? 512),
            'height' => (int) ($row['gif_height'] ?? 512),
            'title'  => (string) ($row['gif_title'] ?? ''),
        ];
    }

    private static function thumbUrl(string $thumbPath, string $pack): ?string
    {
        $root = dirname(__DIR__, 2) . '/';
        $full = $root . ltrim($thumbPath, '/');
        if (is_file($full)) {
            return Present::file($thumbPath);
        }
        $tex = match ($pack) {
            'gobkit-human025'   => 'assets/pets/emotes/texture-christmas.png',
            'gobkit-dino'       => 'assets/pets/emotes/texture-dino.png',
            'gobkit-animal013'  => 'assets/pets/emotes/texture-animal013.png',
            'gobkit-animal010'  => 'assets/pets/emotes/texture-animal010.png',
            default             => null,
        };
        return $tex !== null && is_file($root . $tex) ? Present::file($tex) : null;
    }

    private static function allowedAssetUrl(string $url): bool
    {
        return $url !== ''
            && strlen($url) <= 800
            && preg_match('#^https://[a-z0-9.\-]+/.*assets/pets/emotes/[a-z0-9_]+\.glb(\?.*)?$#i', $url) === 1;
    }
}