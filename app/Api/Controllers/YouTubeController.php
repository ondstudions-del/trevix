<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Reply;
use Trevix\Core\Request;
use Trevix\Services\YouTubeService;

/** Metadatos de un video de YouTube (título, canal, descripción y miniatura) para incrustar en posts. */
final class YouTubeController extends ApiController
{
    /** GET /youtube?v=ID_O_URL */
    public function info(): never
    {
        $raw = Request::query('v') ?: Request::query('url');
        $data = YouTubeService::info($raw);
        if ($data === null) {
            $this->notFound('Enlace de YouTube no válido.');
        }
        Reply::ok($data);
    }

    /** GET /link-preview?url= — vista previa de cualquier enlace (publicaciones y chats). */
    public function link(): never
    {
        $key = (string) $this->uid();
        if (\Trevix\Models\RateLimit::tooManyAttempts('link_preview', $key)) {
            $this->notFound('Sin vista previa.');
        }
        \Trevix\Models\RateLimit::hit('link_preview', $key);
        $data = \Trevix\Services\LinkPreviewService::preview((string) Request::query('url'));
        if ($data === null) {
            $this->notFound('Sin vista previa.');
        }
        Reply::ok($data);
    }
}
