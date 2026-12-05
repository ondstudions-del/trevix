<?php
declare(strict_types=1);

namespace Trevix\Controllers\Admin;

use DomainException;
use Trevix\Core\ActionError;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Core\Session;
use Trevix\Models\Song;
use Trevix\Services\Moderation;
use Trevix\Services\MusicService;

/** Música: revisar las canciones que envían los artistas (aprobar o rechazar) y retirar o restaurar publicadas. */
final class MusicController extends AdminController
{
    public const TABS = [
        'untitled'  => 'Sonidos sin título',
        'pending'   => 'Por revisar',
        'published' => 'Publicadas',
        'rejected'  => 'Rechazadas',
        'removed'   => 'Retiradas por moderación',
        'withdrawn' => 'Retiradas por el artista',
    ];

    public function handle(): void
    {
        $this->guard('music');
        if (Request::isPost()) {
            $this->act();
        }

        $status = $this->filter('status', array_keys(self::TABS)) ?? 'pending';
        $q = mb_substr(trim(Request::query('q')), 0, 100);
        $page = $this->pageNumber();
        $staff = $this->staff();
        $result = $staff !== null
            ? Song::adminList($status, $q, $page, $this->perPage())
            : ['songs' => [], 'hasMore' => false];
        $query = ['status' => $status === 'pending' ? null : $status, 'q' => $q];

        $this->page('music', 'music', [
            'status'  => $status,
            'q'       => $q,
            'counts'  => $staff !== null ? Song::adminCounts() : Song::adminCounts(),
            'songs'   => $result['songs'],
            'prevUrl' => $page > 1 ? $this->sectionUrl('music', $query + ['page' => $page - 1]) : null,
            'nextUrl' => $result['hasMore'] ? $this->sectionUrl('music', $query + ['page' => $page + 1]) : null,
        ]);
    }

    private function act(): never
    {
        $fallback = $this->sectionUrl('music');
        $staff = $this->beginAction('moderator', $fallback);
        $song = Song::findRaw((int) Request::input('id', 0));
        if ($song === null) {
            $this->done($fallback, 'Esta canción ya no existe.', 'error');
        }

        try {
            $message = match (Request::text('action')) {
                'approve' => (function () use ($staff, $song): string {
                    Moderation::approveSong($staff, $song, $this->note());
                    return t('«{title}» ya está en la biblioteca. Avisamos a @{username}.', ['title' => $song['title'], 'username' => $song['username']]);
                })(),
                'reject'  => (function () use ($staff, $song): string {
                    Moderation::rejectSong($staff, $song, (string) $this->note('reason'));
                    return t('Rechazaste «{title}». Avisamos a @{username} con el motivo.', ['title' => $song['title'], 'username' => $song['username']]);
                })(),
                'remove'  => (function () use ($staff, $song): string {
                    Moderation::removeSong($staff, $song, (string) $this->note('reason'));
                    return t('Retiraste «{title}» de la biblioteca.', ['title' => $song['title']]);
                })(),
                'restore' => (function () use ($staff, $song): string {
                    Moderation::restoreSong($staff, $song, $this->note());
                    return t('«{title}» vuelve a estar en la biblioteca.', ['title' => $song['title']]);
                })(),
                'edit'    => (function () use ($staff, $song): string {
                    $title = Request::has('title') ? trim((string) Request::input('title')) : null;
                    if ($title === '') {
                        $title = null;
                    }
                    $artist = Request::has('artist') ? trim((string) Request::input('artist')) : null;
                    if ($artist === '') {
                        $artist = null;
                    }
                    $featuring = Request::has('featuring') ? trim((string) Request::input('featuring')) : null;
                    if ($featuring === '') {
                        $featuring = null;
                    }
                    $removeCover = Request::input('remove_cover') === '1';

                    return MusicService::editSoundStaff(
                        $staff,
                        (int) $song['id'],
                        $title,
                        $artist,
                        $featuring,
                        $removeCover,
                    );
                })(),
                default   => Response::abort(400, 'Acción no válida.'),
            };
            Session::flash('success', $message);
        } catch (DomainException | ActionError $e) {
            Session::flash('error', $e->getMessage());
        }
        $this->redirectBack($fallback);
    }
}
