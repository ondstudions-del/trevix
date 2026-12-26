<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Core\Request;
use Trevix\Services\MediaUpload;
use Trevix\Services\XmasService;

/** Regalos de Navidad: temporada, árboles, regalos secretos, apertura y recuerdos. Importes en USD. */
final class XmasController extends ApiController
{
    /** Versión de los modelos 3D (la app vuelve a descargarlos si sube). */
    public const ASSET_VERSION = 1;

    private const MODELS = ['tree.glb', 'snowman.glb', 'gift_stack.glb', 'gift_presents.glb', 'gift_wrapped.glb', 'gift_blue.glb', 'gift_box.glb'];

    /** GET /xmas/season — estado, fechas, precios, comisión, opciones y el árbol propio de esta temporada. */
    public function season(): never
    {
        $tree = XmasService::myTree($this->user());
        Reply::ok(XmasService::seasonInfo() + ['my_tree_id' => $tree['tree']['id'] ?? null]);
    }

    /** GET /xmas/assets — modelos 3D para guardarlos en el teléfono (se descargan una vez). */
    public function assets(): never
    {
        $root = dirname(__DIR__, 3) . '/assets/xmas/models/';
        $out = [];
        foreach (self::MODELS as $file) {
            $path = $root . $file;
            if (!is_file($path)) {
                continue;
            }
            $out[] = [
                'key'   => pathinfo($file, PATHINFO_FILENAME),
                'file'  => $file,
                'url'   => Present::file('assets/xmas/models/' . $file),
                'bytes' => filesize($path),
            ];
        }
        Reply::ok(['version' => self::ASSET_VERSION, 'assets' => $out]);
    }

    /** POST /xmas/trees (multipart) {message, visibility?, media?} — crea el árbol y su publicación. */
    public function createTree(): never
    {
        $result = XmasService::createTree($this->user(), Input::str('message', false), MediaUpload::collect('media'), Input::str('visibility') ?: 'public');
        $this->created($result);
    }

    /** GET /xmas/trees/{id} */
    public function tree(string $id): never
    {
        Reply::ok(XmasService::treeView($this->user(), (int) $id));
    }

    /** GET /me/xmas/tree — el árbol propio de la temporada (null si aún no lo crea). */
    public function myTree(): never
    {
        Reply::ok(XmasService::myTree($this->user()));
    }

    /** POST /xmas/trees/{id}/gifts {batch_key, items: [{price_cents, color, size, texture, bow, note}]} */
    public function send(string $id): never
    {
        $items = Input::raw('items');
        if (is_string($items)) {
            $items = json_decode($items, true);
        }
        Reply::ok(XmasService::send($this->user(), (int) $id, is_array($items) ? $items : [], Input::str('batch_key')));
    }

    /** POST /xmas/gifts/{id}/open */
    public function open(string $id): never
    {
        Reply::ok(XmasService::open($this->user(), (int) $id));
    }

    /** GET /me/xmas/received?season=&before= */
    public function received(): never
    {
        $season = (int) Request::query('season');
        $page = XmasService::received($this->user(), $season > 0 ? $season : null, max(0, (int) Request::query('before')));
        Reply::ok($page['items'], ['next' => $page['next']]);
    }

    /** GET /me/xmas/sent?before= */
    public function sent(): never
    {
        $page = XmasService::sent($this->user(), max(0, (int) Request::query('before')));
        Reply::ok($page['items'], ['next' => $page['next']]);
    }

    /** GET /me/xmas/memories */
    public function memories(): never
    {
        Reply::ok(XmasService::memories($this->user()));
    }
}
