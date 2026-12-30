<?php
declare(strict_types=1);

namespace Trevix\Services;

use Throwable;
use Trevix\Core\ActionError;
use Trevix\Core\Deferred;
use Trevix\Models\Block;
use Trevix\Models\ChatSettings;
use Trevix\Models\Follow;
use Trevix\Models\Post;
use Trevix\Models\User;

/** Última ubicación de cada cuenta, visible en la información de los chats directos según su audiencia. */
final class UserLocationService
{
    /** Guarda la ubicación de quien entra a TREVIX. false si la cuenta no comparte el mapa. */
    public static function record(int $uid, mixed $lat, mixed $lng, mixed $accuracy): bool
    {
        if (!is_numeric($lat) || !is_numeric($lng) || abs((float) $lat) > 90 || abs((float) $lng) > 180
            || ((float) $lat === 0.0 && (float) $lng === 0.0)) {
            throw new ActionError('La ubicación no es válida.', 422);
        }
        $settings = ChatSettings::of($uid);
        if (!$settings['map_available'] || !$settings['map_consent'] || $settings['map_audience'] === 'nobody') {
            ChatSettings::deleteLocation($uid);
            return false;
        }
        $lat = round((float) $lat, 6);
        $lng = round((float) $lng, 6);
        $meters = is_numeric($accuracy) ? max(0, min(100000, (int) round((float) $accuracy))) : null;

        $before = ChatSettings::location($uid);
        $near = $before !== null && abs($before['lat'] - $lat) < 0.002 && abs($before['lng'] - $lng) < 0.002;
        $place = $near ? $before['place'] : null;
        ChatSettings::saveLocation($uid, $lat, $lng, $meters, $place);
        if ($place === null) {
            Deferred::run(static function () use ($uid, $lat, $lng): void {
                try {
                    ChatSettings::setLocationPlace($uid, $lat, $lng, Geo::reverse($uid, $lat, $lng)['name']);
                } catch (Throwable) {
                }
            });
        }
        return true;
    }

    /** Ubicación de la otra persona de un chat directo, o null si quien mira no puede verla. */
    public static function forConversation(array $conversation, int $viewerId): ?array
    {
        if (($conversation['type'] ?? '') !== 'direct' || empty($conversation['available']) || !empty($conversation['blocked'])) {
            return null;
        }
        $ownerId = (int) ($conversation['user']['id'] ?? 0);
        if ($ownerId <= 0 || $ownerId === $viewerId || Block::exists($viewerId, $ownerId) || Block::exists($ownerId, $viewerId)) {
            return null;
        }
        $owner = User::findActiveById($ownerId);
        if ($owner === null || !Post::viewerIsAdult($ownerId)) {
            return null;
        }
        $settings = ChatSettings::of($ownerId);
        if (!$settings['map_consent'] || $settings['map_audience'] === 'nobody') {
            return null;
        }
        $relation = Follow::relation($viewerId, $ownerId);
        $allowed = match ($settings['map_audience']) {
            'friends'   => !empty($relation['following']) && !empty($relation['follows_you']),
            'followers' => !empty($relation['following']),
            default     => false,
        };
        if (!$allowed) {
            return null;
        }
        $location = ChatSettings::location($ownerId);
        if ($location === null) {
            return null;
        }
        // Si ocultó su actividad, la hora de la última entrada también queda oculta.
        if (empty($conversation['last_seen_at'])) {
            $location['updated_at'] = null;
        }
        return $location;
    }
}
