<?php
declare(strict_types=1);

namespace Trevix\Services;

use RuntimeException;
use Throwable;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Models\Community;
use Trevix\Models\Event;
use Trevix\Models\Interaction;
use Trevix\Models\Notification;
use Trevix\Models\Post;
use Trevix\Models\PostPoll;
use Trevix\Models\ProfileAlert;
use Trevix\Models\RateLimit;
use Trevix\Models\Song;
use Trevix\Models\Story;
use Trevix\Models\User;

/** Crear, editar y eliminar publicaciones, y me gusta / guardados (compartido por la web y la API). */
final class PostService
{
    private const THREAD_ONLY = 'Los hilos solo llevan texto e imágenes.';

    /** Segundos en pantalla a partir de los que una visualización cuenta como «vista con interés». */
    public const LONG_VIEW_SECONDS = 8;

    /**
     * @param array{format?:string, visibility?:string, community_id?:int, shared_post_id?:int, body?:string} $input
     * @param list<array> $files archivos de MediaUpload::collect
     * @return array{id:int, format:string, community_id:?int, shared_id:?int}
     */
    public static function create(array $user, array $input, array $files): array
    {
        $uid = (int) $user['id'];
        $rateKey = 'user:' . $uid;
        Guard::verifiedEmail($user);
        Guard::assertAllowed($user, 'posts');
        Guard::rateLimit('post_create', $rateKey, 'Publicaste muchas veces seguidas. Inténtalo de nuevo en {min} min.');

        $scheduledAt = null;
        if (trim((string) ($input['scheduled_at'] ?? '')) !== '') {
            $scheduledAt = ScheduledPostService::parse((string) $input['scheduled_at']);
            ScheduledPostService::assertRoom($uid);
        }

        $format = (string) ($input['format'] ?? '');
        $format = in_array($format, Post::FORMATS, true) ? $format : 'post';
        if ($format === 'thread' && User::isCreator($user)) {
            throw ActionError::field('format', 'Las cuentas de creador de contenido no publican hilos.');
        }
        $visibility = (string) ($input['visibility'] ?? '') ?: 'public';
        if (!isset(Post::VISIBILITIES[$visibility])) {
            throw ActionError::field('visibility', 'Elige una visibilidad válida.');
        }
        $sharedParam = (int) ($input['shared_post_id'] ?? 0);

        // En una comunidad la visibilidad la decide la comunidad: la publicación se guarda como pública.
        $communityId = null;
        $communityParam = (int) ($input['community_id'] ?? 0);
        if ($communityParam > 0) {
            $community = Community::find($communityParam, $uid);
            if ($community === null || ($community['membership']['status'] ?? '') !== 'active') {
                throw new ActionError('Para publicar en esta comunidad tienes que ser miembro.', 403);
            }
            if ($sharedParam > 0) {
                throw new ActionError('No se pueden compartir publicaciones dentro de una comunidad.');
            }
            $settings = is_array($community['settings'] ?? null) ? $community['settings'] : Community::defaultSettings();
            $who = (string) ($settings['who_can_post'] ?? 'members');
            $role = (string) ($community['membership']['role'] ?? 'member');
            if ($who === 'admins' && !in_array($role, ['owner', 'moderator'], true)) {
                throw new ActionError('Solo los administradores pueden publicar en esta comunidad.', 403);
            }
            $formats = is_array($settings['formats'] ?? null) ? $settings['formats'] : [];
            if (!empty($input['poll']) && empty($formats['polls'])) {
                throw new ActionError('Las encuestas están desactivadas en esta comunidad.', 403);
            }
            if (!empty($input['event_title']) && empty($formats['events'])) {
                throw new ActionError('Los eventos están desactivados en esta comunidad.', 403);
            }
            if (!empty($input['gif']) && empty($formats['gif'])) {
                throw new ActionError('Los GIF están desactivados en esta comunidad.', 403);
            }
            if ($files !== [] && array_key_exists('files', $formats) && empty($formats['files'])) {
                throw new ActionError('Los archivos están desactivados en esta comunidad.', 403);
            }
            $communityId = $community['id'];
            $visibility = 'public';
        }
        $listingData = null;
        if ($communityId !== null) {
            $commKind = $community['kind'] ?? 'club';
            if ($commKind === 'sales') {
                if ($sharedParam > 0 || $format === 'thread') {
                    throw new ActionError('En comunidades de ventas solo publica productos (publicación con foto).', 403);
                }
                $listingData = ListingService::parseInput($input);
                $listingErrors = ListingService::validate($community, $listingData);
                if ($listingErrors !== []) {
                    throw ActionError::fields($listingErrors);
                }
                if ($body === '' && ($listingData['title'] ?? '') !== '') {
                    $body = (string) $listingData['title'];
                }
            }
        }
        if ($visibility === 'subscribers') {
            if ($sharedParam > 0) {
                throw ActionError::field('visibility', 'Los compartidos no pueden ser solo para suscriptores.');
            }
            CollaboratorService::assertCanPublishExclusive($uid);
        }

        $body = Guard::cleanText((string) ($input['body'] ?? ''));
        $maxBody = (int) Config::get('app.limits.post_body');
        if (mb_strlen($body) > $maxBody) {
            throw ActionError::field('body', t('El texto no puede superar los {n} caracteres.', ['n' => $maxBody]));
        }

        $sharedId = null;
        $songParam = (int) ($input['song_id'] ?? 0);
        if ($sharedParam > 0) {
            $sharedId = self::resolveShareTarget($sharedParam, $uid);
            if ($files !== []) {
                throw ActionError::field('media', 'Al compartir una publicación no se pueden adjuntar archivos.');
            }
            if ($songParam > 0) {
                throw ActionError::field('song_id', 'Al compartir una publicación no se puede añadir música.');
            }
            $format = 'post';
        }
        if ($format === 'thread' && $songParam > 0) {
            throw ActionError::field('song_id', self::THREAD_ONLY);
        }
        $song = $songParam > 0 ? MusicService::resolveForUse($songParam, (int) ($input['song_start'] ?? 0), $uid) : null;
        $extras = self::extras($input, $format, $files, $sharedId !== null);
        // Cámara de reels: filtro de color de los adjuntos y video grabado sobre la canción (sin sonido propio).
        $filter = StoryOverlays::filter((string) ($input['filter'] ?? ''));
        $songSync = in_array((string) ($input['song_sync'] ?? ''), ['1', 'true'], true);
        if ($songSync && ($song === null || count($files) !== 1)) {
            throw ActionError::field('song_sync', 'Un video sincronizado con la música lleva un solo video y una canción.');
        }

        if ($format === 'thread' && $body === '') {
            throw ActionError::field('body', 'Escribe el texto del hilo.');
        }
        if ($body === '' && $files === [] && $sharedId === null && $song === null && $extras['gif'] === null
            && $extras['event'] === null && $extras['life_event'] === null) {
            throw ActionError::field('body', 'Escribe algo o adjunta una imagen, un video, un GIF o una canción.');
        }
        $poll = self::poll($input, $format, $body, $files, $sharedId !== null || $song !== null || $extras['gif'] !== null
            || $extras['event'] !== null || $extras['life_event'] !== null);

        RateLimit::hit('post_create', $rateKey);

        try {
            $media = MediaUpload::storeAll($files, MediaUpload::collect('poster')[0] ?? null, $format === 'thread');
        } catch (RuntimeException $e) {
            throw ActionError::field('media', $e->getMessage());
        }
        if ($songSync && ($media[0]['type'] ?? '') !== 'video') {
            foreach ($media as $item) {
                MediaUpload::delete($item['path']);
            }
            throw ActionError::field('song_sync', 'Un video sincronizado con la música lleva un solo video y una canción.');
        }
        foreach ($media as $i => $item) {
            $media[$i]['filter'] = $filter;
            $media[$i]['song_sync'] = $songSync && $item['type'] === 'video';
        }
        if ($listingData !== null && $media === []) {
            throw ActionError::field('media', 'Sube al menos una imagen del producto.');
        }
        $isAdult = in_array((string) ($input['is_adult'] ?? ''), ['1', 'true', 'on'], true);
        $spoiler = in_array((string) ($input['spoiler'] ?? ''), ['1', 'true', 'on'], true);
        $temporary = in_array((string) ($input['temporary'] ?? ''), ['1', 'true', 'on'], true);
        if ($isAdult && $media === [] && $extras['gif'] === null) {
            throw ActionError::field('is_adult', 'El contenido para adultos debe incluir al menos una foto o un video.');
        }

        $cover = null;
        $originalSound = $song === null && $visibility === 'public' && $communityId === null;
        $scheduleMeta = [
            'original_sound' => $originalSound && array_filter($media, static fn (array $m): bool => $m['type'] === 'video' && !empty($m['has_audio'])) !== [],
        ];

        $eventId = null;
        try {
            if ($extras['event'] !== null) {
                try {
                    $cover = ImageUpload::storeProfileImage('event_cover', 'event_cover');
                } catch (RuntimeException $e) {
                    throw ActionError::field('event_cover', $e->getMessage());
                }
                $eventId = Event::create($uid, $extras['event'] + ['cover_path' => $cover]);
            }
            $postId = Post::create($uid, $format, $body !== '' ? $body : null, $visibility, $media, $sharedId, $communityId, $song, [
                'background' => $extras['background'],
                'life_event' => $extras['life_event'],
                'location'   => $extras['location'],
                'gif'        => $extras['gif'],
                'event_id'   => $eventId,
                'is_adult'   => $isAdult,
                'spoiler'    => $spoiler,
                'temporary'  => $temporary,
                'poll'       => $poll,
                'scheduled_at'  => $scheduledAt,
                'schedule_meta' => $scheduleMeta,
            ]);
        } catch (Throwable $e) {
            foreach ($media as $item) {
                MediaUpload::delete($item['path']);
            }
            if ($eventId !== null) {
                Event::delete($eventId);
            }
            ImageUpload::delete($cover);
            throw $e;
        }
        if ($listingData !== null) {
            ListingService::attach($postId, $listingData);
        }
        $result = ['id' => $postId, 'format' => $format, 'community_id' => $communityId, 'shared_id' => $sharedId];
        if ($scheduledAt !== null) {
            return $result + ['scheduled_at' => $scheduledAt];
        }
        self::afterPublish($uid, (int) $postId, $body, $media, $originalSound, $sharedId, $communityId);

        return $result;
    }

    /** Efectos de una publicación que acaba de salir: sonido original, avisos, y revisión de contenido. */
    public static function afterPublish(int $uid, int $postId, string $body, array $media, bool $originalSound, ?int $sharedId, ?int $communityId): void
    {
        self::registerOriginalSound($uid, $postId, $media, $originalSound);
        self::notifyNewPost($uid, $postId, $body, $sharedId, $communityId);
        if ($sharedId !== null) {
            InterestService::fromPost($uid, $sharedId, InterestService::SHARE);
        } else {
            ContentAi::analyzeLater($postId);
        }
    }

    /**
     * Encuesta enviada al publicar (poll_options: de 2 a 4 respuestas; poll_days: 1, 3 o 7), ya validada. La pregunta
     * es el texto de la publicación y no lleva archivos, música, GIF, evento ni compartido ($withOther).
     *
     * @return array{options: list<string>, days: int}|null
     */
    private static function poll(array $input, string $format, string $body, array $files, bool $withOther): ?array
    {
        $raw = $input['poll_options'] ?? null;
        if (is_string($raw) && str_starts_with(ltrim($raw), '[')) {
            $raw = json_decode($raw, true);
        }
        if (!is_array($raw)) {
            return null;
        }
        $options = [];
        foreach ($raw as $value) {
            $label = is_string($value) ? Guard::cleanText($value) : '';
            if ($label !== '') {
                $options[] = $label;
            }
        }
        if ($options === []) {
            return null;
        }
        if ($format !== 'post' || $files !== [] || $withOther) {
            throw ActionError::field('poll_options', 'Una encuesta se publica solo con su pregunta, sin archivos, música, GIF ni evento.');
        }
        if ($body === '') {
            throw ActionError::field('body', 'Escribe la pregunta de la encuesta.');
        }
        if (count($options) < PostPoll::MIN_OPTIONS || count($options) > PostPoll::MAX_OPTIONS) {
            throw ActionError::field('poll_options', t('La encuesta lleva de {min} a {max} respuestas.', ['min' => PostPoll::MIN_OPTIONS, 'max' => PostPoll::MAX_OPTIONS]));
        }
        $seen = [];
        foreach ($options as $label) {
            if (mb_strlen($label) > PostPoll::OPTION_MAX) {
                throw ActionError::field('poll_options', t('Cada respuesta puede tener hasta {n} caracteres.', ['n' => PostPoll::OPTION_MAX]));
            }
            $key = mb_strtolower($label);
            if (isset($seen[$key])) {
                throw ActionError::field('poll_options', 'Las respuestas de la encuesta no pueden repetirse.');
            }
            $seen[$key] = true;
        }
        $days = (int) ($input['poll_days'] ?? 0) ?: PostPoll::DURATIONS[0];
        if (!in_array($days, PostPoll::DURATIONS, true)) {
            throw ActionError::field('poll_days', 'Elige cuánto dura la encuesta: 1, 3 o 7 días.');
        }
        return ['options' => $options, 'days' => $days];
    }

    /**
     * Voto en la encuesta de una publicación visible.
     * @return array poll actualizada (PostPoll::forPosts)
     */
    public static function votePoll(int $uid, int $postId, int $optionId): array
    {
        $rateKey = 'user:' . $uid;
        Guard::rateLimit('interaction', $rateKey, 'Vas demasiado rápido. Espera un momento.');
        $post = $postId > 0 ? Post::findVisible($postId, $uid) : null;
        if ($post === null || $post['poll'] === null) {
            throw new ActionError('Esta encuesta ya no está disponible.', 404);
        }
        if ($post['poll']['viewer_vote'] === null) {
            if ($post['poll']['ended']) {
                throw new ActionError('Esta encuesta ya terminó.');
            }
            if (!in_array($optionId, array_column($post['poll']['options'], 'id'), true)) {
                throw ActionError::field('option_id', 'Elige una de las respuestas.');
            }
            RateLimit::hit('interaction', $rateKey);
            if (PostPoll::vote($postId, $uid, $optionId)) {
                InterestService::fromPost($uid, $postId, InterestService::COMMENT);
            }
        }
        return PostPoll::forPosts([$postId], $uid)[$postId];
    }

    /**
     * «No me importa»: la publicación sale del feed y de los reels de la persona y sus hashtags y temas pierden
     * puntos, así se le muestra menos de ese tipo de contenido. Con $active = false se deshace.
     */
    public static function notInterested(int $uid, int $postId, bool $active = true): bool
    {
        $rateKey = 'user:' . $uid;
        Guard::rateLimit('interaction', $rateKey, 'Vas demasiado rápido. Espera un momento.');
        $post = $postId > 0 ? Post::findRaw($postId) : null;
        if ($post === null || ($active && Post::findVisible($postId, $uid) === null)) {
            throw new ActionError('Esta publicación ya no está disponible.', 404);
        }
        if ((int) $post['user_id'] === $uid) {
            throw new ActionError('Es tu publicación: puedes ocultarla o eliminarla desde su menú.');
        }
        RateLimit::hit('interaction', $rateKey);
        if (Interaction::setNotInterested($uid, $postId, $active)) {
            InterestService::fromPost($uid, $postId, $active ? -InterestService::NOT_INTERESTED : InterestService::NOT_INTERESTED);
        }
        return $active;
    }

    /**
     * Un video público con sonido propio y sin canción registra su «sonido original» a nombre de quien lo publica,
     * para que otras personas lo usen. Si falla, la publicación sigue igual (el sonido es un extra).
     */
    private static function registerOriginalSound(int $uid, int $postId, array $media, bool $eligible): void
    {
        $videos = array_values(array_filter($media, static fn (array $m): bool => $m['type'] === 'video'));
        if (!$eligible || count($videos) !== 1 || empty($videos[0]['has_audio']) || (int) ($videos[0]['duration_seconds'] ?? 0) < 2) {
            return;
        }
        try {
            Post::attachOriginalSound($postId, Song::createOriginal($uid, $postId, $videos[0]));
        } catch (Throwable $e) {
            error_log('TREVIX sonido original: ' . $e->getMessage());
        }
    }

    /**
     * Lugar, fondo de color (hilos), GIF, acontecimiento importante y evento enviados al publicar, ya validados.
     *
     * @return array{background:?string, life_event:?string, location:?array, gif:?array, event:?array}
     */
    private static function extras(array $input, string $format, array $files, bool $isShare): array
    {
        $errors = [];
        $out = ['background' => null, 'life_event' => null, 'location' => null, 'gif' => null, 'event' => null];

        if ($format === 'thread') {
            $event = $input['event'] ?? null;
            $postOnly = [
                'life_event'    => trim((string) ($input['life_event'] ?? '')) !== '',
                'location_name' => trim((string) ($input['location_name'] ?? '')) !== '',
                'gif'           => trim((string) ($input['gif_id'] ?? '')) !== '',
                'event'         => is_array($event) && trim((string) ($event['title'] ?? '')) !== '',
            ];
            foreach (array_keys(array_filter($postOnly)) as $field) {
                $errors[$field] = self::THREAD_ONLY;
            }
            if ($errors !== []) {
                throw ActionError::fields($errors);
            }
        }

        $background = trim((string) ($input['background'] ?? ''));
        if ($background !== '') {
            if (!in_array($format, ['post', 'thread'], true)) {
                $errors['background'] = 'El fondo de color es para publicaciones de texto.';
            } elseif (!isset(Story::BACKGROUNDS[$background])) {
                $errors['background'] = 'Elige un fondo válido.';
            } elseif ($files !== [] || $isShare || (int) ($input['song_id'] ?? 0) > 0 || trim((string) ($input['gif_id'] ?? '')) !== '' || !empty($input['poll'])) {
                $errors['background'] = 'Una publicación con fondo de color va solo con texto.';
            } elseif (preg_match('~(?:https?://|www\.)~i', (string) ($input['body'] ?? '')) === 1) {
                $errors['background'] = 'Una publicación con fondo de color va solo con texto.';
            } else {
                $out['background'] = $background;
            }
        }

        $lifeEvent = trim((string) ($input['life_event'] ?? ''));
        if ($lifeEvent !== '') {
            if (!isset(Post::LIFE_EVENTS[$lifeEvent])) {
                $errors['life_event'] = 'Elige un acontecimiento de la lista.';
            } else {
                $out['life_event'] = $lifeEvent;
            }
        }

        $place = Guard::cleanText((string) ($input['location_name'] ?? ''));
        if ($place !== '') {
            $lat = $input['location_lat'] ?? null;
            $lng = $input['location_lng'] ?? null;
            $hasCoords = is_numeric($lat) && is_numeric($lng);
            if (mb_strlen($place) > 120) {
                $errors['location_name'] = 'El nombre del lugar no puede superar los 120 caracteres.';
            } elseif ($hasCoords && (abs((float) $lat) > 90 || abs((float) $lng) > 180)) {
                $errors['location_name'] = 'La ubicación no es válida.';
            } else {
                // Coordenadas redondeadas a ~100 m: muestran la zona sin revelar la dirección exacta.
                $out['location'] = [
                    'name' => $place,
                    'lat'  => $hasCoords ? round((float) $lat, 3) : null,
                    'lng'  => $hasCoords ? round((float) $lng, 3) : null,
                ];
            }
        }

        $gifId = trim((string) ($input['gif_id'] ?? ''));
        if ($gifId !== '') {
            $gifKind = (string) ($input['gif_kind'] ?? 'gif');
            if ($gifKind !== 'sticker') {
                $errors['gif'] = 'Los GIF se publican desde la galería del teléfono.';
            } elseif ($files !== [] || $isShare) {
                $errors['gif'] = 'Un sticker se publica sin fotos ni videos.';
            } else {
                $out['gif'] = Giphy::resolve($gifId, 'sticker');
            }
        }

        $event = $input['event'] ?? null;
        if (is_array($event) && trim((string) ($event['title'] ?? '')) !== '') {
            if ($isShare || $files !== [] || $out['gif'] !== null) {
                $errors['event'] = 'Un evento se publica con su portada, sin otros archivos.';
            } else {
                [$out['event'], $eventErrors] = self::eventFields($event);
                $errors += $eventErrors;
            }
        }

        if ($errors !== []) {
            throw ActionError::fields($errors);
        }
        return $out;
    }

    /** @return array{0: ?array, 1: array<string, string>} datos del evento y errores por campo */
    private static function eventFields(array $event): array
    {
        $errors = [];
        $title = Guard::cleanText((string) ($event['title'] ?? ''));
        $place = Guard::cleanText((string) ($event['place'] ?? ''));
        $description = Guard::cleanText((string) ($event['description'] ?? ''));
        $starts = self::parseDateTime((string) ($event['starts_at'] ?? ''));
        $endsRaw = trim((string) ($event['ends_at'] ?? ''));
        $ends = $endsRaw !== '' ? self::parseDateTime($endsRaw) : null;

        if (mb_strlen($title) < 3 || mb_strlen($title) > 120) {
            $errors['event_title'] = 'El nombre del evento debe tener entre 3 y 120 caracteres.';
        }
        if (mb_strlen($place) < 2 || mb_strlen($place) > 160) {
            $errors['event_place'] = 'Indica el lugar (hasta 160 caracteres).';
        }
        if (mb_strlen($description) > 2000) {
            $errors['event_description'] = 'La descripción no puede superar los 2000 caracteres.';
        }
        if ($starts === null) {
            $errors['event_starts_at'] = 'Indica la fecha y la hora de inicio.';
        } elseif ($starts < new \DateTimeImmutable('-1 hour')) {
            $errors['event_starts_at'] = 'La fecha de inicio ya pasó.';
        } elseif ($starts > new \DateTimeImmutable('+3 years')) {
            $errors['event_starts_at'] = 'La fecha de inicio es demasiado lejana.';
        }
        if ($endsRaw !== '' && ($ends === null || ($starts !== null && $ends <= $starts))) {
            $errors['event_ends_at'] = 'La hora de fin debe ser posterior al inicio.';
        }
        if ($errors !== []) {
            return [null, $errors];
        }
        return [[
            'title'       => $title,
            'place'       => $place,
            'description' => $description !== '' ? $description : null,
            'starts_at'   => $starts->format('Y-m-d H:i:s'),
            'ends_at'     => $ends?->format('Y-m-d H:i:s'),
        ], []];
    }

    /** Fecha y hora de un <input type="datetime-local"> o ISO 8601 (app), en la zona horaria de TREVIX. */
    private static function parseDateTime(string $value): ?\DateTimeImmutable
    {
        $value = trim($value);
        if ($value === '' || strlen($value) > 40) {
            return null;
        }
        foreach (['Y-m-d\TH:i', 'Y-m-d\TH:i:s', 'Y-m-d H:i', 'Y-m-d H:i:s'] as $format) {
            $date = \DateTimeImmutable::createFromFormat('!' . $format, $value);
            if ($date !== false && $date->format($format) === $value) {
                return $date;
            }
        }
        try {
            $date = new \DateTimeImmutable($value);
        } catch (\Exception) {
            return null;
        }
        return preg_match('/^\d{4}-\d{2}-\d{2}T/', $value) ? $date->setTimezone(new \DateTimeZone(date_default_timezone_get())) : null;
    }

    /**
     * Edita texto, visibilidad y canción de una publicación propia ya cargada con Post::findVisible.
     * $song: null = no tocar la canción; ['id' => 0] = quitarla; ['id' => N, 'start' => S] = ponerla o cambiarla.
     * Devuelve true si algo cambió.
     *
     * @param array{id:int, start?:int}|null $song
     */
    /**
     * @param list<int> $removeMediaIds ids de post_media a quitar
     * @param list<array> $addMedia resultado de MediaUpload::storeAll (solo imágenes)
     */
    public static function update(array $post, string $body, string $visibility, ?array $song = null, array $removeMediaIds = [], array $addMedia = []): bool
    {
        $body = Guard::cleanText($body);
        $visibility = $post['community'] !== null ? 'public' : $visibility;
        $maxBody = (int) Config::get('app.limits.post_body');
        $maxFiles = (int) Config::get('app.uploads.max_files_per_post', 10);
        $current = $post['song'] ?? null;
        $postId = (int) $post['id'];

        $songChanged = false;
        $newSong = null;
        if ($song !== null) {
            $songId = (int) ($song['id'] ?? 0);
            $start = (int) ($song['start'] ?? 0);
            if ($songId <= 0) {
                $songChanged = $current !== null;
            } elseif ($current === null || $songId !== (int) $current['id'] || $start !== (int) $current['start']) {
                if ($post['shared'] !== null || $post['shared_missing']) {
                    throw ActionError::field('song_id', 'No se puede añadir música a una publicación compartida.');
                }
                if ($post['format'] === 'thread') {
                    throw ActionError::field('song_id', self::THREAD_ONLY);
                }
                $newSong = MusicService::resolveForUse($songId, $start, (int) $post['user']['id']);
                $songChanged = $current === null || $newSong['id'] !== (int) $current['id'] || $newSong['start'] !== (int) $current['start'];
            }
        }
        $hasSong = $songChanged ? $newSong !== null : $current !== null;

        $removeMediaIds = array_values(array_unique(array_filter(array_map('intval', $removeMediaIds), static fn (int $id): bool => $id > 0)));
        $hasVideo = Post::hasVideoMedia($postId);
        if ($addMedia !== []) {
            foreach ($addMedia as $m) {
                if (($m['type'] ?? '') === 'video') {
                    throw ActionError::field('media', 'Al editar solo puedes añadir fotos, no videos.');
                }
            }
            if ($hasVideo) {
                throw ActionError::field('media', 'Una publicación con video no admite fotos adicionales.');
            }
        }

        $currentCount = Post::mediaCount($postId);
        $removeCount = 0;
        if ($removeMediaIds !== []) {
            $owned = array_column($post['media'] ?? [], 'id');
            foreach ($removeMediaIds as $id) {
                if (!in_array($id, $owned, true)) {
                    throw ActionError::field('remove_media_ids', 'Una de las fotos ya no está en la publicación.');
                }
            }
            $removeCount = count($removeMediaIds);
        }
        $finalCount = $currentCount - $removeCount + count($addMedia);
        if ($finalCount > $maxFiles) {
            throw ActionError::field('media', t('Puedes adjuntar hasta {n} archivos.', ['n' => $maxFiles]));
        }

        $errors = [];
        if (!isset(Post::VISIBILITIES[$visibility])) {
            $errors['visibility'] = 'Elige una visibilidad válida.';
        } elseif ($visibility === 'subscribers' && $post['visibility'] !== 'subscribers') {
            if ($post['shared'] !== null || $post['shared_missing']) {
                $errors['visibility'] = 'Los compartidos no pueden ser solo para suscriptores.';
            } elseif (!CollaboratorService::canPublishExclusive((int) $post['user']['id'])) {
                $errors['visibility'] = 'Activa tu plan de colaborador para publicar solo para suscriptores.';
            }
        }
        if (mb_strlen($body) > $maxBody) {
            $errors['body'] = t('El texto no puede superar los {n} caracteres.', ['n' => $maxBody]);
        } elseif ($body === '' && $post['format'] === 'thread') {
            $errors['body'] = 'Un hilo necesita texto.';
        } elseif ($body === '' && $finalCount === 0 && $post['shared'] === null && !$post['shared_missing'] && !$hasSong) {
            $errors['body'] = 'Escribe algo: la publicación no tiene archivos adjuntos ni música.';
        }
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }

        $mediaChanged = $removeMediaIds !== [] || $addMedia !== [];
        if ($body === $post['body'] && $visibility === $post['visibility'] && !$songChanged && !$mediaChanged) {
            return false;
        }
        $isNewUse = $newSong !== null && ($current === null || $newSong['id'] !== (int) $current['id']);
        Post::update($postId, $body !== '' ? $body : null, $visibility, $songChanged, $newSong, $isNewUse);
        if ($removeMediaIds !== []) {
            foreach (Post::removeMedia($postId, $removeMediaIds) as $file) {
                MediaUpload::delete($file['path'] ?? null);
                MediaUpload::delete($file['poster'] ?? null);
            }
        }
        if ($addMedia !== []) {
            Post::appendMedia($postId, $addMedia);
        }
        if ($body !== $post['body'] || $mediaChanged) {
            ContentAi::analyzeLater($postId, true);
        }
        Notification::notifyMentions((int) $post['user']['id'], $body, $postId, null, [], Mentions::extract($post['body']));
        return true;
    }

    /** Publicación propia y publicada, lista para editar; si no, 404. */
    public static function findOwnEditable(int $postId, int $uid): array
    {
        $raw = $postId > 0 ? Post::findRaw($postId) : null;
        $post = $raw !== null && (int) $raw['user_id'] === $uid && $raw['status'] === 'published' ? Post::findVisible($postId, $uid) : null;
        if ($post === null) {
            throw new ActionError('No encontramos esa publicación entre las tuyas.', 404);
        }
        return $post;
    }

    public static function delete(int $uid, int $postId): void
    {
        $post = $postId > 0 ? Post::findRaw($postId) : null;
        if ($post === null || (int) $post['user_id'] !== $uid) {
            throw new ActionError('No puedes eliminar esta publicación.', 403);
        }
        Post::delete($post);
    }

    /**
     * Me gusta o guardado. Con $active = null alterna; con true / false deja ese estado (la API).
     *
     * @return array{active: bool, count: int}
     */
    public static function interact(string $kind, int $uid, int $postId, ?bool $active = null): array
    {
        $rateKey = 'user:' . $uid;
        Guard::rateLimit('interaction', $rateKey, 'Vas demasiado rápido. Espera un momento.');
        $post = $postId > 0 ? Post::findVisible($postId, $uid) : null;
        if ($post === null) {
            throw new ActionError('Esta publicación ya no está disponible.', 404);
        }

        $current = $kind === 'like' ? (bool) $post['viewer_liked'] : (bool) $post['viewer_saved'];
        if ($active !== null && $active === $current) {
            return ['active' => $current, 'count' => (int) ($kind === 'like' ? $post['likes_count'] : $post['saves_count'])];
        }

        RateLimit::hit('interaction', $rateKey);
        $result = Interaction::toggle($kind, $uid, $postId);
        if ($result['active']) {
            InterestService::fromPost($uid, $postId, $kind === 'like' ? InterestService::LIKE : InterestService::SAVE);
        }
        if ($kind === 'like') {
            $ownerId = (int) $post['user']['id'];
            $result['active']
                ? Notification::notify($ownerId, $uid, 'like', $postId)
                : Notification::remove($ownerId, $uid, 'like', $postId);
        }
        return $result;
    }

    /**
     * Señales de lo que la persona mira: 'view' (segundos que la tuvo en pantalla; al pasar LONG_VIEW_SECONDS suma
     * interés una vez) o 'share' (la compartió fuera de TREVIX). Las publicaciones propias no cuentan.
     */
    public static function signal(int $uid, int $postId, string $kind, int $seconds = 0): void
    {
        $rateKey = 'user:' . $uid;
        Guard::rateLimit('post_signal', $rateKey, 'Vas demasiado rápido. Espera un momento.');
        $post = $postId > 0 ? Post::findVisible($postId, $uid) : null;
        if ($post === null) {
            throw new ActionError('Esta publicación ya no está disponible.', 404);
        }
        if ((int) $post['user']['id'] === $uid) {
            return;
        }
        RateLimit::hit('post_signal', $rateKey);
        if ($kind === 'share') {
            InterestService::fromPost($uid, $postId, InterestService::SHARE);
            Post::incrementShares((int) $post['id']);
            return;
        }
        $before = Post::recordWatch($postId, $uid, $seconds);
        if ($before < self::LONG_VIEW_SECONDS && $seconds >= self::LONG_VIEW_SECONDS) {
            InterestService::fromPost($uid, $postId, InterestService::LONG_VIEW);
        }
    }

    /**
     * Solo se comparten publicaciones públicas y visibles. Si el objetivo ya es un "compartido",
     * se comparte la publicación original para no anidar citas.
     */
    private static function resolveShareTarget(int $postId, int $uid): int
    {
        $target = Post::findVisible($postId, $uid);
        if ($target !== null && $target['shared'] !== null && $target['body'] === '' && $target['media'] === []) {
            $target = $target['shared'];
        }
        if ($target === null || !empty($target['shared_missing'])) {
            throw new ActionError('La publicación que intentas compartir ya no está disponible.', 404);
        }
        if ($target['visibility'] !== 'public') {
            throw new ActionError('Solo se pueden compartir publicaciones públicas.');
        }
        if (($target['community']['visibility'] ?? 'public') === 'private') {
            throw new ActionError('Las publicaciones de comunidades privadas no se pueden compartir.');
        }
        return (int) $target['id'];
    }

    /**
     * Avisa al autor de la publicación compartida (si puede ver el compartido), a los mencionados,
     * a miembros de la comunidad y a quienes activaron la campana del perfil.
     */
    private static function notifyNewPost(int $uid, int $postId, string $body, ?int $sharedId, ?int $communityId = null): void
    {
        $notified = [];
        if ($sharedId !== null) {
            $original = Post::findRaw($sharedId);
            $ownerId = $original !== null ? (int) $original['user_id'] : 0;
            if ($ownerId > 0 && Post::findVisible($postId, $ownerId) !== null && Notification::notify($ownerId, $uid, 'share', $postId)) {
                $notified[] = $ownerId;
            }
        }
        if ($communityId !== null && $communityId > 0) {
            foreach (Community::activeMemberIds($communityId, $uid, 200) as $memberId) {
                if (in_array($memberId, $notified, true)) {
                    continue;
                }
                if (Notification::notifyCommunityActivity($memberId, $uid, 'community', $communityId, $postId, null, 1)) {
                    $notified[] = $memberId;
                }
            }
        }
        Notification::notifyMentions($uid, $body, $postId, null, $notified);
        if ($communityId === null) {
            ProfileAlert::fire('new_post', $uid, $postId);
        }
    }
}
