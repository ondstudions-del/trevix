<?php
declare(strict_types=1);

namespace Trevix\Controllers;

use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Core\Session;
use Trevix\Middleware\Authenticate;
use Trevix\Models\LiveSession;
use Trevix\Models\User;
use Trevix\Services\LiveKitService;

/** Página pública compartible de un live (livekit-live.php?id=). */
final class LiveKitLiveController extends Controller
{
    public function show(): void
    {
        Authenticate::allowGuest();
        $id = (int) Request::query('id');
        if ($id < 1) {
            Response::abort(404, t('Esta transmisión no existe o ya no está disponible.'));
        }

        $session = LiveSession::find($id);
        if ($session === null || ($session['kind'] ?? '') !== 'live') {
            Response::abort(404, t('Esta transmisión no existe o ya no está disponible.'));
        }

        $host = User::findActiveById((int) $session['host_user_id']);
        if ($host === null) {
            Response::abort(404, t('Esta transmisión no existe o ya no está disponible.'));
        }

        $status = (string) ($session['status'] ?? '');
        $titleRaw = trim((string) ($session['title'] ?? ''));
        $hostName = (string) ($host['display_name'] ?: $host['username']);
        $pageTitle = ($titleRaw !== '' ? $titleRaw : t('En vivo')) . ' · ' . $hostName . ' · TREVIX';
        $description = t('{name} está en vivo en TREVIX. Inicia sesión o crea una cuenta para mirar la transmisión.', [
            'name' => $hostName,
        ]);
        $cover = trim((string) ($session['cover_url'] ?? ''));
        $ogImage = $cover !== ''
            ? (str_starts_with($cover, 'http') ? $cover : absolute_url(ltrim($cover, '/')))
            : (!empty($host['avatar_path']) ? absolute_url((string) $host['avatar_path']) : null);
        $canonical = absolute_url('livekit-live.php', ['id' => $id]);
        $viewer = Auth::user();
        $guest = $viewer === null;

        $join = null;
        $ended = $status !== 'active';
        $error = null;

        if (!$guest && !$ended) {
            try {
                $join = LiveKitService::token($viewer, $id);
            } catch (ActionError $e) {
                $error = $e->getMessage();
                if ($e->status === 410) {
                    $ended = true;
                }
            } catch (\Throwable $e) {
                $error = t('No se pudo conectar con la transmisión.');
            }
        }

        if ($guest) {
            Session::set('_intended', (string) ($_SERVER['REQUEST_URI'] ?? ('livekit-live.php?id=' . $id)));
        }

        $this->render('pages/livekit-live', [
            'title'       => $pageTitle,
            'description' => $description,
            'ogImage'     => $ogImage,
            'canonical'   => $canonical,
            'ogType'      => 'video.other',
            'robots'      => 'index,follow,max-image-preview:large',
            'activeNav'   => '',
            'layoutWide'  => true,
            'aside'       => [],
            'session'     => $session,
            'host'        => $host,
            'guest'       => $guest,
            'ended'       => $ended,
            'error'       => $error,
            'join'        => $join,
            'viewer'      => $viewer,
        ]);
    }
}
