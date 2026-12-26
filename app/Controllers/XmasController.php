<?php
declare(strict_types=1);

namespace Trevix\Controllers;

use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Core\Session;
use Trevix\Middleware\Authenticate;
use Trevix\Middleware\VerifyCsrf;
use Trevix\Services\MediaUpload;
use Trevix\Services\XmasService;

/**
 * Regalos de Navidad en la web (xmas.php): ?tree=ID muestra un árbol en 3D; sin parámetros (o ?mine=1) lleva al árbol
 * propio de la temporada o al formulario para crearlo. Los envíos y aperturas pasan por XmasService (mismas reglas
 * que la app: valor y nota secretos hasta abrir, dinero retenido hasta entonces).
 */
final class XmasController extends Controller
{
    public function show(): void
    {
        Authenticate::allowGuest();
        if (Request::isPost()) {
            $this->act();
        }
        $viewer = Auth::user();
        $treeId = (int) Request::query('tree');
        $season = XmasService::seasonInfo();
        if ($treeId < 1 && $viewer !== null) {
            $mine = XmasService::myTree($viewer);
            if ($mine !== null) {
                Response::redirect(url('xmas.php', ['tree' => $mine['tree']['id']]));
            }
        }
        $view = null;
        if ($treeId > 0) {
            try {
                $view = XmasService::treeView($viewer, $treeId);
            } catch (ActionError $e) {
                Response::abort($e->status, $e->getMessage());
            }
        }
        if ($viewer === null) {
            Session::set('_intended', (string) ($_SERVER['REQUEST_URI'] ?? 'xmas.php'));
        }
        $received = null;
        $sent = null;
        if ($viewer !== null && $view !== null && $view['tree']['is_owner']) {
            $received = XmasService::received($viewer, null, 0)['items'];
        }
        if ($viewer !== null) {
            $sent = XmasService::sent($viewer, 0)['items'];
        }
        $owner = $view['tree']['owner'] ?? null;
        $this->render('pages/xmas', [
            'title'       => $view !== null
                ? t('Árbol de Navidad de {name}', ['name' => $owner['display_name'] ?? '']) . ' · TREVIX'
                : t('Regalos de Navidad') . ' · TREVIX',
            'description' => t('Deja un regalo secreto bajo el árbol de Navidad. Se abren el 1 de enero.'),
            'ogImage'     => $view['tree']['cover_url'] ?? ($owner['avatar_url'] ?? null),
            'activeNav'   => '',
            'layoutWide'  => true,
            'aside'       => [],
            'viewer'      => $viewer,
            'season'      => $season,
            'view'        => $view,
            'received'    => $received,
            'sent'        => $sent,
            'memories'    => $viewer !== null ? XmasService::memories($viewer) : [],
            'batchKey'    => bin2hex(random_bytes(16)),
        ]);
    }

    private function act(): never
    {
        VerifyCsrf::handle();
        $user = $this->requireUser();
        $treeId = (int) Request::input('tree_id', 0);
        $back = $treeId > 0 ? url('xmas.php', ['tree' => $treeId]) : url('xmas.php');
        try {
            switch (Request::text('action')) {
                case 'create_tree':
                    $result = XmasService::createTree($user, Request::text('message', false), MediaUpload::collect('media'), Request::text('visibility') ?: 'public');
                    Session::flash('success', $result['already'] ? t('Ya tenías tu árbol de esta temporada.') : t('¡Tu árbol de Navidad está listo! Compártelo para recibir regalos.'));
                    Response::redirect(url('xmas.php', ['tree' => $result['tree']['id']]));
                case 'send':
                    $qty = max(1, min(XmasService::batchMax(), (int) Request::input('quantity', 1)));
                    $item = [
                        'price_cents' => (int) Request::input('price_cents', 0),
                        'color'       => Request::text('color'),
                        'size'        => Request::text('size'),
                        'texture'     => Request::text('texture'),
                        'bow'         => Request::text('bow'),
                        'note'        => Request::text('note', false),
                    ];
                    $result = XmasService::send($user, $treeId, array_fill(0, $qty, $item), Request::text('batch_key'));
                    Session::flash('success', $result['message'] . ' ' . t('Total: {amount}', ['amount' => $result['total']['formatted']]));
                    Response::redirect($back . '#arbol');
                case 'open':
                    $result = XmasService::open($user, (int) Request::input('gift_id', 0));
                    Session::flash('success', $result['message']);
                    Response::redirect($back . '#regalo-' . (int) Request::input('gift_id', 0));
                default:
                    Response::abort(400, 'Acción no válida.');
            }
        } catch (ActionError $e) {
            Session::flash('error', $e->getMessage());
            if ($e->status === 402) {
                Response::redirect(url('wallet.php') . '#recargar');
            }
            $this->redirectBack($back);
        }
    }
}
