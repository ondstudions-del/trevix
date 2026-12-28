<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use RuntimeException;
use Trevix\Api\Present;
use Trevix\Core\ActionError;
use Trevix\Models\Conversation;
use Trevix\Models\Gift;
use Trevix\Models\LiveObsStaging;
use Trevix\Models\LiveSession;
use Trevix\Models\Post;
use Trevix\Models\User;

final class LiveKitService
{
    public static function requireConfigured(): void
    {
        if (!LiveKitSettings::configured()) {
            throw new RuntimeException('LiveKit no está configurado en el servidor.');
        }
    }

    public static function kindEnabled(string $kind): bool
    {
        return match ($kind) {
            'audio' => \Trevix\Models\AppSetting::flag('livekit_calls_audio'),
            'video' => \Trevix\Models\AppSetting::flag('livekit_calls_video'),
            'live'  => \Trevix\Models\AppSetting::flag('livekit_live_broadcast'),
            default => false,
        };
    }

    /** Resumen público de un live activo (perfil / rail). */
    public static function presentActiveLive(?array $session): ?array
    {
        if ($session === null || ($session['kind'] ?? '') !== 'live' || ($session['status'] ?? '') !== 'active') {
            return null;
        }
        return [
            'id'         => (int) $session['id'],
            'title'      => $session['title'] !== null ? (string) $session['title'] : null,
            'cover_url'  => $session['cover_url'] !== null ? (string) $session['cover_url'] : null,
            'live_mode'  => (string) ($session['live_mode'] ?? 'camera'),
            'is_adult'   => !empty($session['is_adult']),
            'likes'      => (int) ($session['likes_count'] ?? 0),
            'started_at' => $session['started_at'] !== null ? (string) $session['started_at'] : (string) $session['created_at'],
        ];
    }

    /** @return array<string, mixed> */
    public static function startCall(array $caller, int $peerId, string $kind): array
    {
        self::requireConfigured();
        if ($kind !== 'audio') {
            throw new ActionError('Solo están disponibles las llamadas de audio.', 400);
        }
        if (!self::kindEnabled($kind)) {
            throw new ActionError('Este tipo de llamada está desactivado.', 403);
        }
        $uid = (int) $caller['id'];
        if ($peerId === $uid) {
            throw new ActionError('No puedes llamarte a ti mismo.', 400);
        }
        $peer = User::findActiveById($peerId);
        if ($peer === null) {
            throw new ActionError('Esta cuenta no existe.', 404);
        }
        $reason = Conversation::cannotMessage($uid, $peer, Conversation::findDirectId($uid, $peerId));
        if ($reason !== null) {
            throw new ActionError($reason, 403);
        }
        if (LiveSession::activeRingingForPeer($peerId) !== null) {
            throw new ActionError('Esta persona ya tiene una llamada entrante.', 409);
        }

        $room = self::roomName('call', $uid, $peerId);
        $id = LiveSession::insert($room, $kind, $uid, $peerId, 'ringing', null);
        $session = LiveSession::find($id);
        if ($session === null) {
            throw new RuntimeException('No se pudo crear la llamada.');
        }
        LiveKitNotify::incomingCall($peerId, $id, $kind, $caller);
        $out = self::present($session, $caller);
        $out['join'] = self::token($caller, $id);
        return $out;
    }

    /** @return array<string, mixed>|null */
    public static function incoming(array $user): ?array
    {
        self::requireConfigured();
        self::expireStaleRinging();
        $session = LiveSession::ringingForPeer((int) $user['id']);
        if ($session === null) {
            return null;
        }
        return self::present($session, $user);
    }

    /** @return array<string, mixed> */
    public static function acceptCall(array $user, int $sessionId): array
    {
        self::requireConfigured();
        $session = self::sessionForParticipant($user, $sessionId);
        if (!in_array($session['kind'], ['audio', 'video'], true)) {
            throw new ActionError('Esta llamada ya no está disponible.', 409);
        }
        if ($session['status'] === 'active') {
            if ((int) $session['peer_user_id'] !== (int) $user['id']) {
                throw new ActionError('Solo quien recibe la llamada puede aceptarla.', 403);
            }
            $out = self::present($session, $user);
            $out['join'] = self::token($user, $sessionId);
            return $out;
        }
        if ($session['status'] !== 'ringing') {
            throw new ActionError('Esta llamada ya no está disponible.', 409);
        }
        if ((int) $session['peer_user_id'] !== (int) $user['id']) {
            throw new ActionError('Solo quien recibe la llamada puede aceptarla.', 403);
        }
        LiveSession::updateStatus($sessionId, 'active', gmdate('Y-m-d H:i:s'), null);
        $fresh = LiveSession::find($sessionId);
        $out = self::present($fresh ?? $session, $user);
        $out['join'] = self::token($user, $sessionId);
        return $out;
    }

    /** @return array<string, mixed> */
    public static function declineCall(array $user, int $sessionId): array
    {
        $session = self::sessionForParticipant($user, $sessionId);
        if ($session['status'] !== 'ringing') {
            throw new ActionError('Esta llamada ya no está sonando.', 409);
        }
        LiveSession::updateStatus($sessionId, 'declined', null, gmdate('Y-m-d H:i:s'));
        $peerId = $session['peer_user_id'] !== null ? (int) $session['peer_user_id'] : 0;
        if ($peerId > 0) {
            LiveKitNotify::callEnded($peerId, $sessionId);
        }
        $fresh = LiveSession::find($sessionId);
        return self::present($fresh ?? $session, $user);
    }

    /** Reserva RTMP para OBS antes de «Iniciar LIVE» (servidor + clave en la app). */
    public static function prepareObsLive(array $host): array
    {
        if (!self::kindEnabled('live')) {
            throw new ActionError('El live está desactivado.', 403);
        }
        if (\Trevix\Services\Agora\AgoraSettings::useAgoraForObs()) {
            return \Trevix\Services\Agora\AgoraObsService::prepare($host);
        }
        self::requireConfigured();
        if (!User::isStreamer($host)) {
            throw new ActionError('Solo las cuentas Stream pueden emitir en vivo.', 403);
        }
        $uid = (int) $host['id'];
        $staging = LiveObsStaging::forHost($uid);
        if ($staging !== null && trim((string) ($staging['obs_rtmp_url'] ?? '')) !== '' && trim((string) ($staging['obs_stream_key'] ?? '')) !== '') {
            return self::obsBundleFromRows($staging, null);
        }
        // Sala fija por host: antes se generaba room aleatorio y se acumulaban ingress en LiveKit (cuota «ingress minutes»).
        $room = ($staging !== null && trim((string) ($staging['room_name'] ?? '')) !== '')
            ? (string) $staging['room_name']
            : ('trevix-live-obs-' . $uid);
        if ($staging !== null
            && trim((string) ($staging['obs_rtmp_url'] ?? '')) === ''
            && trim((string) ($staging['obs_stream_key'] ?? '')) === '') {
            $fromCloud = LiveKitIngress::findRtmpForRoomPublic($room);
            if ($fromCloud !== null) {
                LiveObsStaging::upsert($uid, $room, $fromCloud['ingress_id'], $fromCloud['rtmp_url'], $fromCloud['stream_key']);
                return self::obsBundleFromRows([
                    'obs_rtmp_url'   => $fromCloud['rtmp_url'],
                    'obs_stream_key' => $fromCloud['stream_key'],
                ], null);
            }
        }
        try {
            $ing = LiveKitIngress::ensureRtmpForRoom($room);
        } catch (ActionError $e) {
            if (self::isIngressQuotaError($e)) {
                throw new ActionError(
                    'Cuota de Ingress agotada en LiveKit (máx. 2 en el plan gratis). Borra Ingress huérfanos en livekit.io › Ingress, o amplía el plan.',
                    503,
                );
            }
            throw $e;
        } catch (\Throwable $e) {
            if ($e instanceof ActionError) {
                throw $e;
            }
            throw new ActionError(
                'No se pudo preparar RTMP para OBS. Activa Ingress en LiveKit o inténtalo de nuevo.',
                502,
            );
        }
        LiveObsStaging::upsert($uid, $room, $ing['ingress_id'], $ing['rtmp_url'], $ing['stream_key']);
        return self::obsBundleFromRows([
            'obs_rtmp_url'   => $ing['rtmp_url'],
            'obs_stream_key' => $ing['stream_key'],
        ], null);
    }

    /**
     * Polling público para Browser Source de OBS (comentarios + regalos del live activo).
     *
     * @return array{active:bool, after_msg:int, after_gift:int, messages:list, gifts:list}
     */
    public static function overlayFeed(string $token, int $afterMsg, int $afterGift, string $kind = 'all'): array
    {
        if (!in_array($kind, ['all', 'comments', 'gifts'], true)) {
            $kind = 'all';
        }
        $session = LiveSession::findByOverlayToken($token);
        if (
            $session === null
            || ($session['kind'] ?? '') !== 'live'
            || ($session['status'] ?? '') !== 'active'
            || trim((string) ($session['obs_overlay_token'] ?? '')) === ''
        ) {
            return [
                'active'     => false,
                'after_msg'  => $afterMsg,
                'after_gift' => $afterGift,
                'messages'   => [],
                'gifts'      => [],
            ];
        }
        $sessionId = (int) $session['id'];
        $msgRows = $kind === 'gifts' ? [] : LiveSession::messages($sessionId, $afterMsg, 40);
        $giftRows = $kind === 'comments' ? [] : Gift::recentForLiveSession($sessionId, $afterGift, 20);
        $messages = [];
        foreach ($msgRows as $row) {
            $messages[] = [
                'id'      => (int) $row['id'],
                'body'    => (string) $row['body'],
                'name'    => self::displayName($row),
                'user_id' => (int) $row['user_id'],
            ];
        }
        $gifts = [];
        foreach ($giftRows as $row) {
            $from = self::displayName($row);
            $giftName = (string) $row['gift_name'];
            $gifts[] = [
                'id'          => (int) $row['id'],
                'gift_name'   => $giftName,
                'from'        => $from,
                'line'        => self::giftOverlayLine($from, $giftName),
                'media_url'   => Present::file((string) ($row['media'] ?? '')),
                'price_cents' => (int) ($row['price_cents'] ?? 0),
            ];
        }
        $maxMsg = $afterMsg;
        foreach ($messages as $m) {
            $maxMsg = max($maxMsg, (int) $m['id']);
        }
        $maxGift = $afterGift;
        foreach ($gifts as $g) {
            $maxGift = max($maxGift, (int) $g['id']);
        }
        return [
            'active'     => true,
            'after_msg'  => $maxMsg,
            'after_gift' => $maxGift,
            'messages'   => $messages,
            'gifts'      => $gifts,
        ];
    }

    /**
     * @param array{title?:?string, description?:?string, hashtags?:?string, category?:?string, cover_url?:?string, live_mode?:string, is_adult?:bool} $meta
     * @return array<string, mixed>
     */
    public static function startLive(array $host, array $meta = []): array
    {
        self::requireConfigured();
        if (!self::kindEnabled('live')) {
            throw new ActionError('El live está desactivado.', 403);
        }
        if (!User::isStreamer($host)) {
            throw new ActionError('Solo las cuentas Stream pueden emitir en vivo.', 403);
        }
        $liveMode = (string) ($meta['live_mode'] ?? 'camera');
        if (!in_array($liveMode, LiveSession::LIVE_MODES, true)) {
            throw ActionError::field('live_mode', 'El modo debe ser camera, voice_chat u obs.');
        }
        $uid = (int) $host['id'];
        $prev = LiveSession::activeLiveForUser($uid);
        if ($prev !== null && !empty($prev['obs_ingress_id'])) {
            if (str_starts_with((string) $prev['obs_ingress_id'], 'agora:')) {
                \Trevix\Services\Agora\AgoraObsService::revokeIngress((string) $prev['obs_ingress_id'], (string) ($prev['obs_stream_key'] ?? ''));
            } else {
                LiveKitIngress::delete((string) $prev['obs_ingress_id']);
            }
        }
        self::endActiveLivesAndAnnouncePosts($uid);
        $staging = $liveMode === 'obs' ? LiveObsStaging::forHost($uid) : null;
        if ($liveMode !== 'obs') {
            self::discardObsStaging($uid);
        }
        $room = ($staging !== null && trim((string) ($staging['room_name'] ?? '')) !== '')
            ? (string) $staging['room_name']
            : self::roomName('live', $uid, null);
        $clean = self::cleanTitle($meta['title'] ?? null);
        $isAdult = !empty($meta['is_adult']);
        if ($isAdult && !Post::viewerIsAdult($uid)) {
            throw ActionError::field('is_adult', 'Solo las cuentas mayores de edad pueden emitir lives con contenido para adultos.');
        }
        $insertMeta = [
            'description' => self::cleanOptionalText($meta['description'] ?? null, 2000),
            'hashtags'    => self::cleanOptionalText($meta['hashtags'] ?? null, 255),
            'category'    => self::cleanOptionalText($meta['category'] ?? null, 64),
            'cover_url'   => self::cleanOptionalText($meta['cover_url'] ?? null, 512),
            'live_mode'   => $liveMode,
            'is_adult'    => $isAdult ? 1 : 0,
        ];
        if ($liveMode === 'obs' || str_starts_with($room, 'trevix-live-obs-')) {
            LiveSession::releaseRoomNameForReuse($room);
        }
        $id = LiveSession::insert($room, 'live', $uid, null, 'active', $clean, $insertMeta);
        LiveSession::updateStatus($id, 'active', gmdate('Y-m-d H:i:s'), null);
        $session = LiveSession::find($id);
        if ($session === null) {
            throw new RuntimeException('No se pudo iniciar el live.');
        }
        if ($liveMode === 'obs') {
            $overlayToken = bin2hex(random_bytes(24));
            try {
                if (
                    $staging !== null
                    && trim((string) ($staging['obs_rtmp_url'] ?? '')) !== ''
                    && trim((string) ($staging['obs_stream_key'] ?? '')) !== ''
                    && (string) ($staging['room_name'] ?? '') === $room
                ) {
                    LiveSession::setObsIngress(
                        $id,
                        (string) ($staging['obs_ingress_id'] ?? ''),
                        (string) $staging['obs_rtmp_url'],
                        (string) $staging['obs_stream_key'],
                    );
                    LiveObsStaging::clear($uid);
                } elseif (\Trevix\Services\Agora\AgoraSettings::useAgoraForObs()) {
                    $ing = \Trevix\Services\Agora\AgoraObsGateway::createStreamingKey(
                        $room,
                        \Trevix\Services\Agora\AgoraObsService::publisherUid($uid),
                    );
                    LiveSession::setObsIngress($id, $ing['ingress_id'], $ing['rtmp_url'], $ing['stream_key']);
                    self::discardObsStaging($uid);
                } else {
                    $ing = LiveKitIngress::ensureRtmpForRoom($room);
                    LiveSession::setObsIngress($id, $ing['ingress_id'], $ing['rtmp_url'], $ing['stream_key']);
                    self::discardObsStaging($uid);
                }
                LiveSession::setObsOverlayToken($id, $overlayToken);
                $session = LiveSession::find($id) ?? $session;
            } catch (ActionError $e) {
                LiveSession::updateStatus($id, 'ended', null, gmdate('Y-m-d H:i:s'));
                throw $e;
            } catch (\Throwable) {
                LiveSession::updateStatus($id, 'ended', null, gmdate('Y-m-d H:i:s'));
                throw new ActionError(
                    'No se pudo preparar la transmisión para OBS. Activa Ingress en LiveKit o inténtalo de nuevo.',
                    502,
                );
            }
        }
        try {
            self::createLiveAnnouncePost($host, $id, $clean, $insertMeta);
            $session = LiveSession::find($id) ?? $session;
        } catch (\Throwable) {
        }
        try {
            LiveKitNotify::liveStarted($host, $id, $clean);
        } catch (\Throwable) {
        }
        $out = self::present($session, $host);
        $out['join'] = self::token($host, $id);
        return $out;
    }

    /** @return list<array<string, mixed>> */
    public static function listLives(array $viewer): array
    {
        self::requireConfigured();
        if (!self::kindEnabled('live')) {
            return [];
        }
        $rows = LiveSession::activeLives((int) $viewer['id']);
        $out = [];
        foreach ($rows as $row) {
            if (!empty($row['is_adult']) && !Post::viewerIsAdult((int) $viewer['id'])) {
                continue;
            }
            $item = self::present($row, $viewer);
            $item['is_following'] = !empty($row['is_following']);
            $out[] = $item;
        }
        return $out;
    }

    /** @return array{token: string, url: string, session: array} */
    public static function token(array $user, int $sessionId): array
    {
        $current = LiveSession::find($sessionId);
        if (self::isEndedLive($current)) {
            self::endedLiveHost($user, $current);
            throw new ActionError('Esta sesión ya terminó.', 410, ['reason' => 'live_ended']);
        }
        $session = self::sessionForParticipant($user, $sessionId, true);
        if (in_array($session['status'], ['ended', 'declined', 'missed'], true)) {
            throw new ActionError('Esta sesión ya terminó.', 410);
        }
        $uid = (int) $user['id'];
        $isHost = (int) $session['host_user_id'] === $uid;
        if ($session['kind'] === 'live' && !empty($session['is_adult']) && !$isHost && !Post::viewerIsAdult($uid)) {
            throw new ActionError('Este live es solo para mayores de edad.', 403);
        }
        if ($session['kind'] === 'live' && $session['status'] === 'active') {
            LiveSession::touchAudience($sessionId, $uid);
        }
        $liveMode = (string) ($session['live_mode'] ?? 'camera');
        self::requireConfigured();
        $creds = LiveKitSettings::resolve();
        $identity = 'u' . (int) $user['id'];
        $name = (string) ($user['display_name'] ?: $user['username']);
        $isLive = $session['kind'] === 'live';

        $canPublish = $isLive ? $isHost : true;
        if ($isLive && $isHost && $liveMode === 'obs') {
            $canPublish = false;
        }
        if ($isLive && !$isHost) {
            if ($liveMode === 'voice_chat' && LiveSession::speakerStatus($sessionId, (int) $user['id']) === 'active') {
                $canPublish = true;
            } else {
                $canPublish = false;
            }
        }
        $grant = [
            'roomJoin'       => true,
            'room'           => (string) $session['room_name'],
            'canPublish'     => $canPublish,
            'canSubscribe'   => true,
            'canPublishData' => true,
        ];

        $jwt = LiveKitToken::create(
            $creds['api_key'],
            $creds['api_secret'],
            $identity,
            $name,
            $grant,
            6 * 3600,
        );

        $join = [
            'url'     => $creds['url'],
            'token'   => $jwt,
            'session' => self::present($session, $user),
        ];
        if ($isLive && $isHost && $liveMode === 'obs') {
            $obs = self::obsCredentials($session);
            if ($obs !== null) {
                $join['obs'] = $obs;
            }
        }
        if (
            $isLive
            && $liveMode === 'obs'
            && \Trevix\Services\Agora\AgoraSettings::useAgoraForObs()
        ) {
            $hostId = (int) $session['host_user_id'];
            $playback = \Trevix\Services\Agora\AgoraObsService::playbackForUser(
                $user,
                (string) $session['room_name'],
                \Trevix\Services\Agora\AgoraObsService::publisherUid($hostId),
                false,
            );
            if ($playback !== null) {
                $join['playback'] = $playback;
            }
        }
        return $join;
    }

    /** @return array<string, mixed> */
    public static function end(array $user, int $sessionId): array
    {
        $session = self::sessionForParticipant($user, $sessionId, true);
        $uid = (int) $user['id'];
        $isHost = (int) $session['host_user_id'] === $uid;
        $isPeer = $session['peer_user_id'] !== null && (int) $session['peer_user_id'] === $uid;
        if ($session['kind'] === 'live' && !$isHost) {
            // Espectador sale: no cierra el live para los demás.
            return self::present($session, $user);
        }
        if (!$isHost && !$isPeer) {
            throw new ActionError('No puedes terminar esta sesión.', 403);
        }
        if (in_array($session['status'], ['ended', 'declined', 'missed'], true)) {
            return self::present($session, $user);
        }
        if (in_array($session['kind'], ['audio', 'video'], true) && $session['status'] === 'ringing') {
            $isCaller = (int) $session['host_user_id'] === $uid;
            $next = $isCaller ? 'missed' : 'declined';
            LiveSession::updateStatus($sessionId, $next, null, gmdate('Y-m-d H:i:s'));
            $fresh = LiveSession::find($sessionId) ?? $session;
            $peerId = $fresh['peer_user_id'] !== null ? (int) $fresh['peer_user_id'] : 0;
            if ($peerId > 0) {
                LiveKitNotify::callEnded($peerId, $sessionId);
            }
            if ($next === 'missed') {
                self::recordMissedCallInChat($fresh);
            }
            return self::present($fresh, $user);
        }
        LiveSession::updateStatus($sessionId, 'ended', null, gmdate('Y-m-d H:i:s'));
        if ($session['kind'] === 'live' && $isHost) {
            if (!empty($session['obs_ingress_id'])) {
                if (str_starts_with((string) $session['obs_ingress_id'], 'agora:')) {
                    \Trevix\Services\Agora\AgoraObsService::revokeIngress(
                        (string) $session['obs_ingress_id'],
                        (string) ($session['obs_stream_key'] ?? ''),
                    );
                } else {
                    LiveKitIngress::delete((string) $session['obs_ingress_id']);
                }
            }
            $gifts = Gift::totalCentsForLiveSession($sessionId);
            LiveSession::setGiftsTotal($sessionId, $gifts);
            self::deleteLiveAnnouncePost($session);
        }
        $fresh = LiveSession::find($sessionId);
        return self::present($fresh ?? $session, $user);
    }

    /** Cierra lives previos del host y borra sus posts de anuncio. */
    private static function endActiveLivesAndAnnouncePosts(int $hostId): void
    {
        foreach (LiveSession::activeLivesWithAnnounceForHost($hostId) as $row) {
            if (!empty($row['announce_post_id'])) {
                self::deleteAnnouncePostById((int) $row['announce_post_id'], $hostId);
            }
        }
        LiveSession::endActiveLivesForHost($hostId);
    }

    /**
     * @param array{description?:?string, hashtags?:?string, category?:?string, cover_url?:?string, live_mode?:string, is_adult?:int} $meta
     */
    private static function createLiveAnnouncePost(array $host, int $sessionId, ?string $title, array $meta): void
    {
        $uid = (int) $host['id'];
        if ($uid < 1 || $sessionId < 1) {
            return;
        }
        $name = trim((string) ($host['display_name'] ?: $host['username'] ?? ''));
        $titlePart = $title !== null && trim($title) !== '' ? trim($title) : null;
        $body = $titlePart !== null
            ? ('🔴 EN VIVO · ' . $titlePart)
            : ('🔴 EN VIVO · ' . ($name !== '' ? $name : 'TREVIX'));
        if (mb_strlen($body) > 500) {
            $body = mb_substr($body, 0, 497) . '…';
        }
        $visibility = !empty($host['is_private']) ? 'followers' : 'public';
        $extras = [];
        if (!empty($meta['is_adult'])) {
            $extras['is_adult'] = 1;
        }
        $postId = Post::create($uid, 'post', $body, $visibility, [], null, null, null, $extras);
        if ($postId < 1) {
            return;
        }
        LiveSession::setAnnouncePostId($sessionId, $postId);
        try {
            \Trevix\Models\ProfileAlert::fire('new_post', $uid, $postId);
        } catch (\Throwable) {
        }
    }

    /** @param array<string, mixed> $session */
    private static function deleteLiveAnnouncePost(array $session): void
    {
        $postId = (int) ($session['announce_post_id'] ?? 0);
        $hostId = (int) ($session['host_user_id'] ?? 0);
        if ($postId > 0 && $hostId > 0) {
            self::deleteAnnouncePostById($postId, $hostId);
        }
    }

    private static function deleteAnnouncePostById(int $postId, int $hostId): void
    {
        try {
            $post = Post::findRaw($postId);
            if ($post !== null && (int) ($post['user_id'] ?? 0) === $hostId) {
                Post::delete($post);
            }
        } catch (\Throwable) {
        }
    }

    /** @return array<string, mixed> */
    public static function show(array $user, int $sessionId): array
    {
        $session = LiveSession::find($sessionId);
        if ($session === null) {
            throw new ActionError('Esta sesión no existe.', 404);
        }
        $uid = (int) $user['id'];
        if ($session['kind'] === 'live' && !empty($session['is_adult']) && (int) $session['host_user_id'] !== $uid) {
            if (!Post::viewerIsAdult($uid)) {
                throw new ActionError('Este live es solo para mayores de edad.', 403);
            }
        }
        if (in_array($session['kind'], ['audio', 'video'], true) && $session['status'] === 'ringing') {
            self::expireStaleRinging();
            $session = LiveSession::find($sessionId) ?? $session;
        }
        if ($session['kind'] === 'live' && $session['status'] === 'active') {
            return self::present($session, $user);
        }
        if (self::isEndedLive($session)) {
            $host = self::endedLiveHost($user, $session);
            if ((int) $session['host_user_id'] !== $uid) {
                return [
                    'id'      => (int) $session['id'],
                    'kind'    => 'live',
                    'status'  => 'ended',
                    'host'    => [
                        'id'           => (int) $host['id'],
                        'username'     => (string) $host['username'],
                        'display_name' => (string) $host['display_name'],
                        'avatar_url'   => Present::user($host)['avatar_url'],
                    ],
                    'is_host' => false,
                ];
            }
        }
        return self::present(self::sessionForParticipant($user, $sessionId), $user);
    }

    private static function isEndedLive(?array $session): bool
    {
        return $session !== null
            && ($session['kind'] ?? '') === 'live'
            && in_array((string) ($session['status'] ?? ''), ['ended', 'declined', 'missed'], true);
    }

    /** Anfitrión de un live terminado, si quien mira puede ver su perfil. */
    private static function endedLiveHost(array $user, array $session): array
    {
        $uid = (int) $user['id'];
        $hostId = (int) $session['host_user_id'];
        $host = User::findActiveById($hostId);
        if ($host === null) {
            throw new ActionError('No tienes acceso a esta sesión.', 403);
        }
        if ($uid !== $hostId) {
            if (\Trevix\Models\Block::exists($hostId, $uid) || \Trevix\Models\Block::exists($uid, $hostId)) {
                throw new ActionError('No tienes acceso a esta sesión.', 403);
            }
            if (!empty($session['is_adult']) && !Post::viewerIsAdult($uid)) {
                throw new ActionError('Este live es solo para mayores de edad.', 403);
            }
        }
        return $host;
    }

    /** @return array{likes:int} */
    public static function like(array $user, int $sessionId): array
    {
        self::requireConfigured();
        $session = LiveSession::find($sessionId);
        if ($session === null || $session['kind'] !== 'live' || $session['status'] !== 'active') {
            throw new ActionError('Este live ya no está disponible.', 404);
        }
        return ['likes' => LiveSession::bumpLikes($sessionId)];
    }

    /**
     * @return array{id:int, body:string, user:array, created_at:string}
     */
    public static function postMessage(array $user, int $sessionId, string $body, ?int $replyToId = null): array
    {
        self::requireConfigured();
        $session = LiveSession::find($sessionId);
        if ($session === null || $session['kind'] !== 'live' || $session['status'] !== 'active') {
            throw new ActionError('Este live ya no está disponible.', 404);
        }
        $body = trim(preg_replace('/\s+/u', ' ', $body) ?? '');
        if ($body === '') {
            throw ActionError::field('body', 'Escribe un comentario.');
        }
        if (mb_strlen($body) > 280) {
            throw ActionError::field('body', 'El comentario puede tener como máximo 280 caracteres.');
        }
        $id = LiveSession::addMessage($sessionId, (int) $user['id'], $body, $replyToId);
        return [
            'id'          => $id,
            'body'        => $body,
            'reply_to_id' => $replyToId,
            'user'        => Present::user($user),
            'created_at'  => gmdate('c'),
        ];
    }

    /**
     * Anfitrión e invitados en micrófono (voice chat). Cualquier participante del live puede consultarlo.
     *
     * @return array{host: array, speakers: list<array{status: string, user: array}>}
     */
    public static function stageRoster(array $user, int $sessionId): array
    {
        self::requireConfigured();
        $session = self::sessionForParticipant($user, $sessionId, true);
        if ($session['kind'] !== 'live' || $session['status'] !== 'active') {
            throw new ActionError('Este live ya no está disponible.', 404);
        }
        if (($session['live_mode'] ?? 'camera') !== 'voice_chat') {
            throw new ActionError('Este live no es de chat de voz.', 400);
        }
        $hostRow = User::findActiveById((int) $session['host_user_id']);
        if ($hostRow === null) {
            throw new ActionError('Este live ya no está disponible.', 404);
        }
        return [
            'host'     => Present::user($hostRow),
            'speakers' => self::presentSpeakers($sessionId),
        ];
    }

    /** @return array<string, mixed> */
    public static function inviteSpeaker(array $host, int $sessionId, int $userId): array
    {
        self::requireConfigured();
        $session = self::requireActiveVoiceLive($host, $sessionId);
        if ($userId === (int) $host['id']) {
            throw new ActionError('El host ya está en el live.', 400);
        }
        $target = User::findActiveById($userId);
        if ($target === null) {
            throw new ActionError('Esta cuenta no existe.', 404);
        }
        if (!LiveSession::isInAudience($sessionId, $userId)) {
            throw new ActionError('Solo puedes invitar a quien ya está viendo el live.', 400);
        }
        $cur = LiveSession::speakerStatus($sessionId, $userId);
        if ($cur === 'active' || $cur === 'invited') {
            throw new ActionError('Este usuario ya está invitado o hablando.', 409);
        }
        if (LiveSession::countSpeakerSlotsUsed($sessionId) >= LiveSession::MAX_VOICE_SPEAKERS) {
            throw new ActionError('Ya hay el máximo de participantes en micrófono (8).', 409);
        }
        LiveSession::inviteSpeaker($sessionId, $userId);
        return ['speakers' => self::presentSpeakers($sessionId)];
    }

    /** @return list<array<string, mixed>> */
    public static function listViewers(array $host, int $sessionId): array
    {
        self::requireConfigured();
        self::requireActiveVoiceLive($host, $sessionId);
        $rows = LiveSession::listAudience($sessionId);
        return array_map(static function (array $r): array {
            $status = $r['speaker_status'] !== null ? (string) $r['speaker_status'] : null;
            return [
                'speaker_status' => $status,
                'user'           => Present::user([
                    'id'           => (int) $r['user_id'],
                    'username'     => $r['username'],
                    'display_name' => $r['display_name'],
                    'avatar_path'  => $r['avatar_path'],
                    'is_verified'  => $r['is_verified'],
                ]),
            ];
        }, $rows);
    }

    /** @return array<string, mixed> */
    public static function acceptSpeaker(array $user, int $sessionId): array
    {
        self::requireConfigured();
        $session = LiveSession::find($sessionId);
        if ($session === null || $session['kind'] !== 'live' || $session['status'] !== 'active') {
            throw new ActionError('Este live ya no está disponible.', 404);
        }
        if (($session['live_mode'] ?? 'camera') !== 'voice_chat') {
            throw new ActionError('Este live no admite invitados a micrófono.', 400);
        }
        $uid = (int) $user['id'];
        if (LiveSession::speakerStatus($sessionId, $uid) !== 'invited') {
            throw new ActionError('No tienes una invitación pendiente.', 403);
        }
        if (LiveSession::countActiveSpeakers($sessionId) >= LiveSession::MAX_VOICE_SPEAKERS) {
            throw new ActionError('Ya hay el máximo de participantes en micrófono (8).', 409);
        }
        LiveSession::setSpeakerActive($sessionId, $uid);
        return ['speakers' => self::presentSpeakers($sessionId)];
    }

    /** @return array<string, mixed> */
    public static function removeSpeaker(array $host, int $sessionId, int $userId): array
    {
        self::requireConfigured();
        self::requireActiveVoiceLive($host, $sessionId);
        LiveSession::removeSpeaker($sessionId, $userId);
        return ['speakers' => self::presentSpeakers($sessionId)];
    }

    /** @return list<array{id:int, body:string, user:array, created_at:string}> */
    public static function messages(array $user, int $sessionId, int $afterId = 0): array
    {
        self::requireConfigured();
        $session = LiveSession::find($sessionId);
        if ($session === null || $session['kind'] !== 'live') {
            throw new ActionError('Este live no existe.', 404);
        }
        // Solo participantes o live activo.
        if ($session['status'] !== 'active') {
            self::sessionForParticipant($user, $sessionId, true);
        }
        $rows = $afterId > 0
            ? LiveSession::messages($sessionId, $afterId)
            : LiveSession::recentMessages($sessionId);
        return array_map(static function (array $r): array {
            return [
                'id'          => (int) $r['id'],
                'body'        => (string) $r['body'],
                'reply_to_id' => $r['reply_to_id'] !== null ? (int) $r['reply_to_id'] : null,
                'created_at'  => (string) $r['created_at'],
                'user'        => Present::user([
                    'id'           => (int) $r['user_id'],
                    'username'     => $r['username'],
                    'display_name' => $r['display_name'],
                    'avatar_path'  => $r['avatar_path'],
                    'is_verified'  => $r['is_verified'],
                ]),
            ];
        }, $rows);
    }

    /** @param array<string, mixed> $session */
    private static function present(array $session, array $viewer): array
    {
        $host = isset($session['username'])
            ? [
                'id'           => (int) $session['host_user_id'],
                'username'     => $session['username'],
                'display_name' => $session['display_name'],
                'avatar_path'  => $session['avatar_path'],
                'is_verified'  => $session['is_verified'],
            ]
            : User::findActiveById((int) $session['host_user_id']);
        $peer = $session['peer_user_id'] !== null ? User::findActiveById((int) $session['peer_user_id']) : null;
        $isLive = ($session['kind'] ?? '') === 'live';
        $out = [
            'id'          => (int) $session['id'],
            'room'        => (string) $session['room_name'],
            'kind'        => (string) $session['kind'],
            'status'      => (string) $session['status'],
            'title'       => $session['title'] !== null ? (string) $session['title'] : null,
            'likes'       => (int) ($session['likes_count'] ?? 0),
            'host'        => $host !== null ? Present::user($host) : null,
            'peer'        => $peer !== null ? Present::user($peer) : null,
            'is_host'     => (int) $session['host_user_id'] === (int) $viewer['id'],
            'created_at'  => (string) $session['created_at'],
            'started_at'  => $session['started_at'] !== null ? (string) $session['started_at'] : null,
            'ended_at'    => $session['ended_at'] !== null ? (string) $session['ended_at'] : null,
        ];
        if ($isLive) {
            $out['description']       = $session['description'] !== null ? (string) $session['description'] : null;
            $out['hashtags']          = $session['hashtags'] !== null ? (string) $session['hashtags'] : null;
            $out['category']          = $session['category'] !== null ? (string) $session['category'] : null;
            $out['cover_url']         = $session['cover_url'] !== null ? (string) $session['cover_url'] : null;
            $out['live_mode']         = (string) ($session['live_mode'] ?? 'camera');
            $out['viewers_peak']      = (int) ($session['viewers_peak'] ?? 0);
            $out['gifts_total_cents'] = (int) ($session['gifts_total_cents'] ?? 0);
            $out['unique_viewers']    = (int) ($session['unique_viewers'] ?? 0);
            $out['join_count']        = (int) ($session['join_count'] ?? 0);
            $out['is_adult']          = !empty($session['is_adult']);
            if (($session['status'] ?? '') === 'ended') {
                $out['duration_seconds'] = self::durationSeconds($session);
            }
            if ((string) ($session['live_mode'] ?? '') === 'voice_chat') {
                $st = LiveSession::speakerStatus((int) $session['id'], (int) $viewer['id']);
                if ($st !== null) {
                    $out['speaker_status'] = $st;
                }
            }
            if ((string) ($session['live_mode'] ?? '') === 'obs' && (int) $session['host_user_id'] === (int) $viewer['id']) {
                $obs = self::obsCredentials($session);
                if ($obs !== null) {
                    $out['obs'] = $obs;
                }
            }
        }
        return $out;
    }

    /** @return array{rtmp_url: string, stream_key: string, overlay_url?: string}|null */
    private static function obsCredentials(array $session): ?array
    {
        $overlay = trim((string) ($session['obs_overlay_token'] ?? ''));
        return self::obsBundleFromRows($session, $overlay !== '' ? $overlay : null);
    }

    /** @param array<string, mixed> $row */
    public static function obsBundlePublic(array $row, ?string $overlayToken): ?array
    {
        return self::obsBundleFromRows($row, $overlayToken);
    }

    /** @param array<string, mixed> $row */
    private static function obsBundleFromRows(array $row, ?string $overlayToken): ?array
    {
        $url = trim((string) ($row['obs_rtmp_url'] ?? ''));
        $key = trim((string) ($row['obs_stream_key'] ?? ''));
        if ($url === '' || $key === '') {
            return null;
        }
        $out = ['rtmp_url' => $url, 'stream_key' => $key];
        if ($overlayToken !== null && $overlayToken !== '') {
            $out['overlay_comments_url'] = absolute_url('live-obs-comments.php', ['t' => $overlayToken]);
            $out['overlay_gifts_url'] = absolute_url('live-obs-gifts.php', ['t' => $overlayToken]);
        }
        return $out;
    }

    private static function giftOverlayLine(string $from, string $giftName): string
    {
        $from = $from !== '' ? $from : 'Alguien';
        $giftName = trim($giftName);
        if ($giftName === '') {
            $giftName = 'regalo';
        }
        return $from . ' te regaló 1 ' . $giftName;
    }

    private static function discardObsStaging(int $hostId): void
    {
        $staging = LiveObsStaging::forHost($hostId);
        if ($staging !== null) {
            if (!empty($staging['obs_ingress_id'])) {
                LiveKitIngress::delete((string) $staging['obs_ingress_id']);
            }
            $room = trim((string) ($staging['room_name'] ?? ''));
            if ($room !== '') {
                LiveKitIngress::deleteForRoom($room);
            }
        }
        LiveObsStaging::clear($hostId);
    }

    private static function isIngressQuotaError(ActionError $e): bool
    {
        $msg = strtolower($e->getMessage());
        return str_contains($msg, 'ingress minutes')
            || str_contains($msg, 'ingress_minutes')
            || str_contains($msg, 'límite de ingress')
            || str_contains($msg, 'limite de ingress')
            || str_contains($msg, 'cuota de ingress')
            || str_contains($msg, 'ingress agotad')
            || str_contains($msg, 'ingress object')
            || str_contains($msg, 'total ingress')
            || str_contains($msg, 'object limit')
            || str_contains($msg, 'limit exceeded')
            || str_contains($msg, 'quota');
    }

    /** @param array<string, mixed> $row */
    private static function displayName(array $row): string
    {
        $name = trim((string) ($row['display_name'] ?? ''));
        if ($name !== '') {
            return $name;
        }
        $user = trim((string) ($row['username'] ?? ''));
        return $user !== '' ? $user : 'TREVIX';
    }

    /** @return array<string, mixed> */
    private static function sessionForParticipant(array $user, int $sessionId, bool $allowLiveViewer = false): array
    {
        $session = LiveSession::find($sessionId);
        if ($session === null) {
            throw new ActionError('Esta sesión no existe.', 404);
        }
        $uid = (int) $user['id'];
        $host = (int) $session['host_user_id'];
        $peer = $session['peer_user_id'] !== null ? (int) $session['peer_user_id'] : null;
        if ($uid !== $host && $uid !== $peer) {
            if ($allowLiveViewer && $session['kind'] === 'live' && $session['status'] === 'active') {
                return $session;
            }
            throw new ActionError('No tienes acceso a esta sesión.', 403);
        }
        return $session;
    }

    private static function expireStaleRinging(): void
    {
        foreach (LiveSession::expireStaleRinging() as $row) {
            self::recordMissedCallInChat($row);
            $peerId = $row['peer_user_id'] !== null ? (int) $row['peer_user_id'] : 0;
            if ($peerId > 0) {
                LiveKitNotify::callEnded($peerId, (int) $row['id']);
            }
        }
    }

    /** Aviso «Llamada perdida» en el chat directo entre quien llamó y quien no contestó. */
    private static function recordMissedCallInChat(array $session): void
    {
        if (!in_array((string) ($session['kind'] ?? ''), ['audio', 'video'], true)) {
            return;
        }
        $host = (int) ($session['host_user_id'] ?? 0);
        $peer = $session['peer_user_id'] !== null ? (int) $session['peer_user_id'] : 0;
        if ($host < 1 || $peer < 1) {
            return;
        }
        $convId = Conversation::findDirectId($host, $peer);
        if ($convId === null || $convId < 1) {
            return;
        }
        try {
            Conversation::notice($convId, $host, 'call:missed');
        } catch (\Throwable) {
        }
    }

    private static function roomName(string $prefix, int $a, ?int $b): string
    {
        $suffix = bin2hex(random_bytes(6));
        if ($prefix === 'live') {
            return 'trevix-live-' . $a . '-' . $suffix;
        }
        $lo = min($a, (int) $b);
        $hi = max($a, (int) $b);
        return 'trevix-call-' . $lo . '-' . $hi . '-' . $suffix;
    }

    private static function cleanTitle(?string $title): ?string
    {
        $title = $title !== null ? trim(preg_replace('/\s+/u', ' ', $title) ?? '') : '';
        if ($title === '') {
            return null;
        }
        if (mb_strlen($title) > 120) {
            throw new DomainException('El título del live puede tener como máximo 120 caracteres.');
        }
        return $title;
    }

    private static function cleanOptionalText(?string $text, int $max): ?string
    {
        if ($text === null) {
            return null;
        }
        $text = trim(preg_replace('/\s+/u', ' ', $text) ?? '');
        if ($text === '') {
            return null;
        }
        if (mb_strlen($text) > $max) {
            throw new DomainException('El texto puede tener como máximo ' . $max . ' caracteres.');
        }
        return $text;
    }

    /** @return array<string, mixed> */
    private static function requireActiveVoiceLive(array $host, int $sessionId): array
    {
        $session = LiveSession::find($sessionId);
        if ($session === null || $session['kind'] !== 'live' || $session['status'] !== 'active') {
            throw new ActionError('Este live ya no está disponible.', 404);
        }
        if ((int) $session['host_user_id'] !== (int) $host['id']) {
            throw new ActionError('Solo el host puede gestionar invitados.', 403);
        }
        if (($session['live_mode'] ?? 'camera') !== 'voice_chat') {
            throw new ActionError('Este live no admite invitados a micrófono.', 400);
        }
        return $session;
    }

    /** @return list<array<string, mixed>> */
    private static function presentSpeakers(int $sessionId): array
    {
        return array_map(static function (array $r): array {
            return [
                'status' => (string) $r['status'],
                'user'   => Present::user([
                    'id'           => (int) $r['user_id'],
                    'username'     => $r['username'],
                    'display_name' => $r['display_name'],
                    'avatar_path'  => $r['avatar_path'],
                    'is_verified'  => $r['is_verified'],
                ]),
            ];
        }, LiveSession::listSpeakers($sessionId));
    }

    /** @param array<string, mixed> $session */
    private static function durationSeconds(array $session): ?int
    {
        $start = $session['started_at'] ?? $session['created_at'] ?? null;
        $end = $session['ended_at'] ?? null;
        if ($start === null || $end === null) {
            return null;
        }
        $t0 = strtotime((string) $start);
        $t1 = strtotime((string) $end);
        if ($t0 === false || $t1 === false || $t1 < $t0) {
            return null;
        }
        return $t1 - $t0;
    }
}
