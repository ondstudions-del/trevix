<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Core\ActionError;
use Trevix\Core\Request;
use Trevix\Models\Conversation;
use Trevix\Models\Note;
use Trevix\Models\Story;
use Trevix\Services\AdService;
use Trevix\Services\MediaUpload;
use Trevix\Services\MessageService;
use Trevix\Services\StoryService;

/** Historias de 24 horas: barra con sus elementos, publicar, marcar vistas, quién las vio, borrar y responder. */
final class StoryController extends ApiController
{
    /** GET /stories — grupos de la barra (las propias primero) con todos sus elementos. */
    public function index(): never
    {
        $uid = $this->uid();
        Story::purgeExpired(50);
        $ids = array_map(static fn (array $g) => (int) $g['user']['id'], Story::tray($uid));
        $suggested = array_values(array_diff(Story::suggestedTray($uid), $ids));
        $groups = Story::groupsFor(array_merge($ids, $suggested), $uid);
        $notes = Note::forAuthors($ids, $uid);
        $suggestedSet = array_flip($suggested);
        $tray = array_map(function (array $group) use ($uid, $notes, $suggestedSet): array {
            $group['note'] = $notes[(int) $group['user']['id']] ?? null;
            $group['replyBlocked'] = (int) $group['user']['id'] === $uid ? null : Conversation::cannotMessage(
                $uid,
                $group['user'],
                Conversation::findDirectId($uid, (int) $group['user']['id'])
            );
            $out = Present::storyGroup($group);
            $out['has_unseen'] = !$out['own'] && in_array(false, array_column($out['items'], 'seen'), true);
            $out['suggested'] = isset($suggestedSet[(int) $group['user']['id']]);
            return $out;
        }, $groups);
        // Primer anuncio en la 3.ª burbuja; se repite cada 8 historias al pasar la bandeja / el visor.
        $sponsored = AdService::sponsoredMeta($uid, 'stories', max(1, count($tray)), 3, 8);
        Reply::ok($tray, [
            'sponsored' => $sponsored !== null ? [
                'position' => $sponsored['position'],
                'interval' => $sponsored['interval'] ?? 8,
                'ad'       => Present::ad($sponsored['ad']),
            ] : null,
        ]);
    }

    /**
     * POST /stories — de texto {type: "text", text, background} o multimedia
     * (multipart: type=media, caption?, archivo en «media»; imagen o video corto). Ambas admiten
     * song_id y song_start (inicio del fragmento) para sumar una canción de la biblioteca.
     * live=1: el archivo es el video corto de una foto en movimiento (se muestra en bucle con la etiqueta LIVE).
     */
    public function create(): never
    {
        $length = (int) ($_SERVER['CONTENT_LENGTH'] ?? 0);
        if ($length > 0 && $_POST === [] && $_FILES === [] && !str_contains(strtolower((string) ($_SERVER['CONTENT_TYPE'] ?? '')), 'json')) {
            throw new ActionError('El archivo supera el tamaño que acepta el servidor.', 413);
        }
        $user = $this->user();
        $id = StoryService::create(
            $user,
            Input::str('type') === 'text' ? 'text' : 'media',
            Input::str('text', false),
            Input::str('caption', false),
            Input::str('background'),
            MediaUpload::collect('media'),
            Input::int('song_id'),
            Input::int('song_start'),
            Input::raw('overlays'),
            Input::str('filter'),
            in_array(Input::str('live'), ['1', 'true'], true),
            $private = in_array(Input::str('private'), ['1', 'true'], true)
        );
        $this->created(['id' => $id, 'message' => $private
            ? 'Guardaste la historia solo para ti. La encontrarás en Guardado › Solo yo.'
            : 'Tu historia se publicó. Estará visible durante 24 horas.']);
    }

    /**
     * PATCH /stories/{id} {private: bool} — «Solo yo»: nadie más la ve y no se borra a las 24 horas (queda en
     * Guardado › Solo yo). Al volver a mostrarla, sigue el plazo de 24 horas desde que se publicó.
     */
    public function update(string $id): never
    {
        $private = filter_var(Input::raw('private'), FILTER_VALIDATE_BOOL);
        if (!Story::setPrivate((int) $id, $this->uid(), $private)) {
            $this->notFound('Esta historia ya no está disponible.');
        }
        Reply::ok([
            'private' => $private,
            'message' => $private ? 'Ahora solo tú ves esta historia. Está en Guardado › Solo yo.' : 'Tu historia vuelve a estar visible.',
        ]);
    }

    /** POST /stories/{id}/poll {choice: 0|1} → {counts, total, viewer_choice} */
    public function poll(string $id): never
    {
        Reply::ok(StoryService::vote($this->uid(), (int) $id, Input::int('choice', -1)));
    }

    /** POST /stories/{id}/view */
    public function view(string $id): never
    {
        $uid = $this->uid();
        $story = Story::findVisible((int) $id, $uid);
        if ($story === null) {
            $this->notFound('Esta historia ya no está disponible.');
        }
        Reply::ok(['new' => Story::markViewed($story, $uid)]);
    }

    /** GET /stories/{id}/viewers — solo de las historias propias. */
    public function viewers(string $id): never
    {
        $story = Story::findOwn((int) $id, $this->uid());
        if ($story === null) {
            $this->notFound('Solo puedes ver quién vio tus propias historias.');
        }
        Reply::ok(
            array_map(static fn (array $v) => Present::user($v) + [
                'viewed_at' => Present::date($v['viewed_at']),
                'reaction'  => $v['reaction'],
            ], Story::viewers((int) $story['id'])),
            ['count' => (int) $story['views_count']]
        );
    }

    /**
     * POST /stories/{id}/reaction {emoji} · DELETE /stories/{id}/reaction — reaccionar a una historia ajena.
     * La reacción nueva también llega al autor por mensaje privado (si acepta mensajes de quien reacciona).
     */
    public function react(string $id): never
    {
        $remove = Request::method() === 'DELETE';
        $result = MessageService::reactToStory($this->user(), (int) $id, $remove ? null : Input::str('emoji'));
        Reply::ok([
            'reaction' => $result['reaction'],
            'sent'     => $result['message_id'] !== null,
            'message'  => $remove ? 'Quitaste tu reacción.' : t('Reaccionaste a la historia de @{username}.', ['username' => $result['story']['username']]),
        ]);
    }

    /** DELETE /stories/{id} */
    public function destroy(string $id): never
    {
        Reply::ok(['message' => 'Eliminaste la historia.', 'remaining' => StoryService::delete($this->uid(), (int) $id)]);
    }

    /** POST /stories/{id}/reply {body} — envía un mensaje privado al autor. */
    public function reply(string $id): never
    {
        $result = MessageService::replyToStory($this->user(), (int) $id, Input::str('body', false));
        $this->created([
            'conversation_id' => $result['conversation_id'],
            'message_id'      => $result['message_id'],
            'message'         => t('Enviaste tu respuesta a @{username}.', ['username' => $result['story']['username']]),
        ]);
    }
}
