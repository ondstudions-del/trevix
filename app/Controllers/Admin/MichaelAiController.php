<?php
declare(strict_types=1);

namespace Trevix\Controllers\Admin;

use RuntimeException;
use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Core\Config;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Core\Session;
use Trevix\Models\AppSetting;
use Trevix\Models\AuditLog;
use Trevix\Models\MichaelAi;
use Trevix\Services\Gemini;
use Trevix\Services\Michael;

/** Panel MICHAEL AI: estadísticas, chats, envío manual, pausas y configuración del motor. */
final class MichaelAiController extends AdminController
{
    public function handle(): void
    {
        $this->guard('michael_ai');
        if (Request::isPost()) {
            $this->act();
        }

        $q = trim(Request::text('q', false));
        $page = $this->pageNumber();
        $staff = $this->staff();
        $result = $staff !== null
            ? MichaelAi::adminChats($q !== '' ? $q : null, $page, $this->perPage())
            : ['chats' => [], 'hasMore' => false];
        $query = ['q' => $q !== '' ? $q : null];
        $openId = (int) Request::input('chat', 0);
        $openChat = null;
        $history = [];
        if ($openId > 0 && $staff !== null) {
            foreach ($result['chats'] as $row) {
                if ((int) $row['conversation_id'] === $openId) {
                    $openChat = $row;
                    break;
                }
            }
            if ($openChat === null) {
                $all = MichaelAi::adminChats(null, 1, 200);
                foreach ($all['chats'] as $row) {
                    if ((int) $row['conversation_id'] === $openId) {
                        $openChat = $row;
                        break;
                    }
                }
            }
            if ($openChat !== null) {
                $history = MichaelAi::history($openId, 50);
            }
        }

        $this->page('michael_ai', 'michael-ai', [
            'q'            => $q,
            'chats'        => $result['chats'],
            'openChat'     => $openChat,
            'history'      => $history,
            'account'      => MichaelAi::account(),
            'configured'   => Gemini::configured(),
            'keyHint'      => Gemini::keyHint(),
            'canConfigure' => $staff !== null && Auth::hasRole('admin', $staff),
            'stats'        => $staff !== null ? MichaelAi::stats() : [],
            'logs'         => $staff !== null ? MichaelAi::adminLogs(30) : [],
            'cfg'          => [
                'enabled'       => Michael::enabled(),
                'replies'       => Michael::repliesOn(),
                'replies_flag'  => AppSetting::get('michael_replies') !== '0',
                'mode'          => Michael::mode(),
                'model'         => Michael::model(),
                'pause'         => Michael::pauseHours(),
                'delay'         => Michael::delaySeconds(),
                'memory'        => Michael::memoryOn(),
                'humor'         => Michael::humor(),
                'emoji'         => Michael::emojiLevel(),
                'reply_length'  => Michael::replyLength(),
                'personality'   => AppSetting::get('michael_personality'),
                'perUser'       => (int) Config::get('app.security.rate_limits.michael_reply.max', 40),
                'daily'         => (int) Config::get('app.security.rate_limits.michael_daily.max', 2000),
            ],
            'prevUrl' => $page > 1 ? $this->sectionUrl('michael_ai', $query + ['page' => $page - 1, 'chat' => $openId ?: null]) : null,
            'nextUrl' => $result['hasMore'] ? $this->sectionUrl('michael_ai', $query + ['page' => $page + 1, 'chat' => $openId ?: null]) : null,
        ]);
    }

    private function act(): never
    {
        $fallback = $this->sectionUrl('michael_ai');
        $action = Request::text('action');
        $adminOnly = in_array($action, ['settings', 'toggle', 'test', 'clear_memory'], true);
        $staff = $this->beginAction($adminOnly ? 'admin' : 'moderator', $fallback);
        $conversationId = (int) Request::input('conversation_id', 0);
        $peerUserId = (int) Request::input('peer_user_id', 0);
        try {
            switch ($action) {
                case 'settings':
                    $this->saveSettings($staff, $fallback);
                    break;
                case 'toggle':
                    $this->toggleEnabled($staff, $fallback);
                    break;
                case 'test':
                    try {
                        $test = Michael::testConnection();
                        Session::flash('success', t('Conexión Gemini OK ({model}, {ms} ms).', ['model' => $test['model'], 'ms' => $test['ms']]));
                    } catch (RuntimeException $e) {
                        Session::flash('error', t('No se pudo conectar con Gemini: {error}', ['error' => $e->getMessage()]));
                    }
                    break;
                case 'reply':
                    $sent = Michael::staffReply($staff, $conversationId, $this->cleanText(Request::text('reply', false)));
                    Session::flash('success', t('Mensaje enviado a @{username}. Automatización en pausa en ese chat.', ['username' => $sent['username']]));
                    $fallback = $this->sectionUrl('michael_ai', ['chat' => $conversationId]);
                    break;
                case 'pause_chat':
                    if ($conversationId < 1 || $peerUserId < 1) {
                        throw new ActionError('Chat no válido.', 400);
                    }
                    MichaelAi::ensureChat($conversationId, $peerUserId);
                    MichaelAi::setManualPause($conversationId, true);
                    MichaelAi::logAdmin((int) $staff['id'], 'pause_chat', $conversationId, $peerUserId);
                    Session::flash('success', 'Automatización pausada en ese chat.');
                    $fallback = $this->sectionUrl('michael_ai', ['chat' => $conversationId]);
                    break;
                case 'resume_chat':
                    if ($conversationId < 1 || $peerUserId < 1) {
                        throw new ActionError('Chat no válido.', 400);
                    }
                    MichaelAi::ensureChat($conversationId, $peerUserId);
                    MichaelAi::executeResume($conversationId);
                    MichaelAi::logAdmin((int) $staff['id'], 'resume_chat', $conversationId, $peerUserId);
                    Session::flash('success', 'Automatización reanudada en ese chat.');
                    $fallback = $this->sectionUrl('michael_ai', ['chat' => $conversationId]);
                    break;
                case 'clear_memory':
                    if ($peerUserId < 1 || !MichaelAi::clearMemory($peerUserId)) {
                        Session::flash('info', 'No había memoria que borrar.');
                    } else {
                        MichaelAi::logAdmin((int) $staff['id'], 'clear_memory', $conversationId ?: null, $peerUserId);
                        AuditLog::record((int) $staff['id'], 'michael.clear_memory', 'user', $peerUserId, []);
                        Session::flash('success', 'Memoria de esa persona eliminada.');
                    }
                    $fallback = $this->sectionUrl('michael_ai', ['chat' => $conversationId ?: null]);
                    break;
                default:
                    Response::abort(400, 'Acción no válida.');
            }
        } catch (ActionError $e) {
            Session::flash('error', $e->getMessage());
        }
        $this->redirectBack($fallback);
    }

    private function toggleEnabled(array $staff, string $back): never
    {
        $enabled = Request::input('michael_enabled') === '1' ? '1' : '0';
        $changes = AppSetting::save(['michael_enabled' => $enabled]);
        MichaelAi::logAdmin((int) $staff['id'], 'toggle', null, null, $enabled === '1' ? 'on' : 'off');
        if ($changes === []) {
            $this->done($back, $enabled === '1' ? 'MICHAEL AI ya estaba activado.' : 'MICHAEL AI ya estaba desactivado.', 'info');
        }
        AuditLog::record((int) $staff['id'], 'settings.update', 'settings', null, $changes);
        $this->done($back, $enabled === '1' ? 'MICHAEL AI activado.' : 'MICHAEL AI desactivado.');
    }

    private function saveSettings(array $staff, string $back): never
    {
        $model = Request::text('michael_model');
        if ($model === '') {
            $model = Michael::model();
        }
        if (!isset(Michael::MODELS[$model])) {
            $this->done($back, 'Elige un modelo de la lista.', 'error');
        }
        $pause = Request::text('michael_pause_hours');
        if ($pause === '') {
            $pause = (string) Michael::pauseHours();
        }
        if (!preg_match('/^\d{1,2}$/', $pause) || (int) $pause > 72) {
            $this->done($back, 'La pausa debe ser de 0 a 72 horas.', 'error');
        }
        $delay = Request::text('michael_delay_seconds');
        if ($delay === '') {
            $delay = (string) Michael::delaySeconds();
        }
        if (!preg_match('/^\d{1,2}$/', $delay) || (int) $delay < 1 || (int) $delay > 15) {
            $this->done($back, 'El retraso debe ser de 1 a 15 segundos.', 'error');
        }
        $mode = Request::text('michael_mode') === 'manual' ? 'manual' : 'auto';
        $humor = (string) max(0, min(2, (int) Request::text('michael_humor')));
        $emoji = (string) max(0, min(2, (int) Request::text('michael_emoji')));
        $length = Request::text('michael_reply_length') === 'medium' ? 'medium' : 'short';
        $personality = trim(str_replace("\r\n", "\n", $this->cleanText(Request::text('michael_personality', false))));
        if (mb_strlen($personality) > Michael::MAX_INSTRUCTIONS) {
            $this->done($back, t('Las indicaciones pueden tener como máximo {n} caracteres.', ['n' => Michael::MAX_INSTRUCTIONS]), 'error');
        }
        $enabled = Request::input('michael_enabled') === '1' ? '1' : '0';
        $replies = Request::input('michael_replies') === '1' ? '1' : '0';
        $changes = AppSetting::save([
            'michael_enabled'       => $enabled,
            'michael_replies'       => $replies,
            'michael_mode'          => $mode,
            'michael_model'         => $model,
            'michael_pause_hours'   => (string) (int) $pause,
            'michael_delay_seconds' => (string) (int) $delay,
            'michael_memory'        => Request::input('michael_memory') === '1' ? '1' : '0',
            'michael_humor'         => $humor,
            'michael_emoji'         => $emoji,
            'michael_reply_length'  => $length,
            'michael_personality'   => $personality,
        ]);
        MichaelAi::logAdmin((int) $staff['id'], 'settings', null, null, implode(',', array_keys($changes)));
        if ($changes === []) {
            $this->done($back, 'No había cambios que guardar.', 'info');
        }
        AuditLog::record((int) $staff['id'], 'settings.update', 'settings', null, $changes);
        $this->done($back, 'Configuración de MICHAEL AI guardada.');
    }
}
