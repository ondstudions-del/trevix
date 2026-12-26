<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Controllers\Admin\AuditController as AdminAudit;
use Trevix\Controllers\Admin\SettingsController as AdminSettings;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Core\Request;
use DomainException;
use Trevix\Core\Deferred;
use Trevix\Models\Ad;
use Trevix\Models\AndroidEarlyAccess;
use Trevix\Models\AppSetting;
use Trevix\Models\AuditLog;
use Trevix\Models\Community;
use Trevix\Models\Gift;
use Trevix\Models\PushCampaign;
use Trevix\Models\PushDevice;
use Trevix\Models\RateLimit;
use Trevix\Models\User;
use Trevix\Services\AdService;
use Trevix\Services\EarlyAccessService;
use Trevix\Services\Fcm;
use Trevix\Services\Guard;
use Trevix\Services\MaintenanceService;
use Trevix\Services\Moderation;
use Trevix\Services\PushNotifier;

/** Secciones solo para administradores: comunidades, configuración general y auditoría. */
final class AdminController extends ApiController
{
    /** GET /admin/communities?q=&status=active|suspended&page= */
    public function communities(): never
    {
        $status = Request::query('status');
        $result = Community::adminList(
            mb_substr(Request::query('q'), 0, 100),
            isset(Community::STATUS_LABELS[$status]) ? $status : null,
            $this->pageNumber(),
            $this->limit('admin_page', 25)
        );
        Reply::ok(Present::admin($result['communities']), $this->nextPage($result['hasMore']));
    }

    /** POST /admin/communities/{id}/suspend {reason} */
    public function suspendCommunity(string $id): never
    {
        $staff = $this->begin();
        Moderation::suspendCommunity($staff, $this->community((int) $id), (string) $this->reason());
        Reply::ok(['message' => 'Comunidad suspendida: deja de ser visible y nadie puede publicar en ella.']);
    }

    /** POST /admin/communities/{id}/restore {note?} */
    public function restoreCommunity(string $id): never
    {
        $staff = $this->begin();
        Moderation::restoreCommunity($staff, $this->community((int) $id), $this->reason('note'));
        Reply::ok(['message' => 'Comunidad reactivada.']);
    }

    /** DELETE /admin/communities/{id} {reason} */
    public function deleteCommunity(string $id): never
    {
        $staff = $this->begin();
        Moderation::deleteCommunity($staff, $this->community((int) $id), (string) $this->reason());
        Reply::ok(['message' => 'Comunidad eliminada junto con sus publicaciones.']);
    }

    /** POST /admin/communities/{id}/verify */
    public function verifyCommunity(string $id): never
    {
        $staff = $this->begin();
        try {
            Moderation::verifyCommunity($staff, $this->community((int) $id), true);
        } catch (DomainException $e) {
            throw new ActionError($e->getMessage(), 409);
        }
        Reply::ok(['message' => 'Comunidad verificada.']);
    }

    /** DELETE /admin/communities/{id}/verify */
    public function unverifyCommunity(string $id): never
    {
        $staff = $this->begin();
        try {
            Moderation::verifyCommunity($staff, $this->community((int) $id), false);
        } catch (DomainException $e) {
            throw new ActionError($e->getMessage(), 409);
        }
        Reply::ok(['message' => 'Verificación retirada.']);
    }

    /** POST /admin/communities/{id}/warn {message|reason} */
    public function warnCommunity(string $id): never
    {
        $staff = $this->begin();
        $msg = trim((string) (Input::str('message', false) ?: Input::str('reason', false) ?: ''));
        try {
            Moderation::warnCommunity($staff, $this->community((int) $id), $msg);
        } catch (DomainException $e) {
            throw new ActionError($e->getMessage(), 409);
        }
        Reply::ok(['message' => 'Aviso enviado a administradores y moderadores de la comunidad.']);
    }

    /** GET /admin/early-access?status=pending|approved|rejected&page= */
    public function earlyAccess(): never
    {
        $status = Request::queryIn('status', array_keys(AndroidEarlyAccess::STATUSES), 'pending');
        $page = AndroidEarlyAccess::adminList($status, $this->pageNumber(), $this->limit('admin_page', 25));
        Reply::ok(Present::admin($page['requests']), $this->nextPage($page['hasMore']));
    }

    /** GET /admin/ads?status=pending|active|...&page= */
    public function ads(): never
    {
        $status = Request::query('status') ?: 'pending';
        $page = Ad::adminList($status, $this->pageNumber(), $this->limit('admin_page', 25));
        Reply::ok(Present::admin($page['items']), $this->nextPage($page['hasMore']));
    }

    /** POST /admin/ads/{id}/approve | reject — revisión ODA-DS. */
    public function adAction(string $id, string $action): never
    {
        $staff = $this->begin();
        $aid = (int) $id;
        $note = (string) ($this->reason('note') ?? '');
        match ($action) {
            'approve' => AdService::review($staff, $aid, true, $note),
            'reject'  => AdService::review($staff, $aid, false, (string) $this->reason()),
            default   => throw new ActionError('Acción no válida.', 400),
        };
        $message = $action === 'approve'
            ? 'Aprobaste el anuncio: ya se está mostrando en el feed.'
            : 'Rechazaste el anuncio y devolvimos el pago a su monedero.';
        Reply::ok(['message' => $message]);
    }

    /** POST /admin/early-access/{id}/accept | reject {note?} */
    public function earlyAccessAction(string $id, string $action): never
    {
        $staff = $this->begin();
        $note = $this->reason('note');
        $eid = (int) $id;
        try {
            if ($action === 'accept') {
                $row = EarlyAccessService::accept($staff, $eid, $note);
                $message = t('Aceptaste a {name} ({email}). Se envió el correo con el enlace.', [
                    'name' => $row['full_name'], 'email' => $row['email'],
                ]);
            } elseif ($action === 'reject') {
                EarlyAccessService::reject($staff, $eid, $note);
                $message = t('Rechazaste la solicitud.');
            } else {
                throw new ActionError('Acción no válida.', 400);
            }
        } catch (DomainException $e) {
            throw new ActionError($e->getMessage(), 409);
        }
        Reply::ok(['message' => $message]);
    }

    /** GET /admin/gifts — catálogo y estadísticas de envíos. */
    public function gifts(): never
    {
        Reply::ok(Present::admin(Gift::adminList()));
    }

    /** GET /admin/push/campaigns — últimos envíos masivos. */
    public function pushCampaigns(): never
    {
        $configured = false;
        $stats = ['android' => 0, 'ios' => 0, 'failing' => 0, 'users' => 0, 'total' => 0];
        $campaigns = [];
        try {
            $configured = Fcm::configured();
            $stats = PushDevice::stats();
            $stats['total'] = (int) ($stats['android'] ?? 0) + (int) ($stats['ios'] ?? 0);
            $campaigns = PushCampaign::recent(30);
        } catch (\Throwable) {
            // La pantalla de la app debe cargar aunque FCM o la tabla fallen.
        }
        Reply::ok(Present::admin([
            'configured' => $configured,
            'stats'      => $stats,
            'campaigns'  => $campaigns,
        ]));
    }

    /** POST /admin/push {audience, title, body, link?, username?} */
    public function pushSend(): never
    {
        $staff = $this->begin();
        if (!Fcm::configured()) {
            throw new ActionError('Firebase Cloud Messaging no está configurado en el servidor.', 503);
        }
        $audience = Input::str('audience');
        $audiences = ['all' => true, 'android' => true, 'ios' => true, 'user' => true];
        if (!isset($audiences[$audience])) {
            throw new ActionError('Elige a quién enviar el aviso.', 400);
        }
        $title = mb_substr(trim((string) preg_replace('/\s+/u', ' ', Guard::cleanText(Input::str('title', false)))), 0, 80);
        $body = mb_substr(trim((string) preg_replace('/\s+/u', ' ', Guard::cleanText(Input::str('body', false)))), 0, 240);
        if ($title === '' || $body === '') {
            throw new ActionError('Escribe el título y el texto del aviso.', 400);
        }
        $linkRaw = trim(Input::str('link', false));
        $link = $linkRaw === '' ? null : ltrim($linkRaw, '/');
        $targetId = null;
        if ($audience === 'user') {
            $target = User::findByUsername(ltrim(Input::str('username'), '@'));
            if ($target === null || ($target['status'] ?? 'active') !== 'active') {
                throw new ActionError('No encontramos una cuenta activa con ese nombre de usuario.', 404);
            }
            $targetId = (int) $target['id'];
        }
        $platform = in_array($audience, PushDevice::PLATFORMS, true) ? $audience : null;
        $total = PushDevice::count($platform, $targetId);
        if ($total === 0) {
            throw new ActionError($audience === 'user'
                ? 'Esa persona no tiene la app con avisos activos en ningún teléfono.'
                : 'Todavía no hay teléfonos registrados para ese envío.', 409);
        }
        $key = (string) $staff['id'];
        Guard::rateLimit('push_campaign', $key, 'Enviaste muchos avisos seguidos. Espera {min} min.');
        RateLimit::hit('push_campaign', $key);
        $id = PushCampaign::create((int) $staff['id'], $title, $body, $link, $audience, $targetId, $total);
        AuditLog::record((int) $staff['id'], 'push.send', 'push_campaign', $id, [
            'audience' => $audience, 'target_user_id' => $targetId, 'devices' => $total, 'title' => $title,
        ]);
        Deferred::run(static fn () => PushNotifier::campaign($id));
        Reply::ok(['message' => t('Enviando el aviso a {n} teléfonos.', ['n' => $total]), 'campaign_id' => $id]);
    }

    /** GET /admin/settings */
    public function settings(): never
    {
        $all = AppSetting::all();
        $flags = [];
        foreach (AdminSettings::FLAGS as $key => $flag) {
            $flags[$key] = ['value' => ($all[$key] ?? '0') === '1', 'label' => t($flag['label']), 'hint' => t($flag['hint'])];
        }
        Reply::ok([
            'flags'                 => $flags,
            'site_announcement'     => (string) ($all['site_announcement'] ?? ''),
            'max_announcement'      => (int) Config::get('app.limits.site_announcement', 200),
        ]);
    }

    /** PATCH /admin/settings {registration_open?, require_email_verification?, maintenance_mode?, site_announcement?} */
    public function updateSettings(): never
    {
        $staff = $this->begin();
        $all = AppSetting::all();
        $values = [];
        foreach (array_keys(AdminSettings::FLAGS) as $key) {
            $flag = Input::bool($key);
            $values[$key] = $flag === null ? (($all[$key] ?? '0') === '1' ? '1' : '0') : ($flag ? '1' : '0');
        }
        $announcement = Input::has('site_announcement')
            ? trim((string) preg_replace('/\s+/u', ' ', Guard::cleanText(Input::str('site_announcement', false))))
            : (string) ($all['site_announcement'] ?? '');
        $max = (int) Config::get('app.limits.site_announcement', 200);
        if (mb_strlen($announcement) > $max) {
            throw ActionError::field('site_announcement', t('El aviso puede tener como máximo {n} caracteres.', ['n' => $max]));
        }
        $values['site_announcement'] = $announcement;

        $changes = AppSetting::save($values);
        if ($changes !== []) {
            AuditLog::record((int) $staff['id'], 'settings.update', 'settings', null, $changes);
            MaintenanceService::afterSettingsChange((int) $staff['id'], $changes);
        }
        Reply::ok([
            'message' => $changes !== [] ? 'Configuración guardada.' : 'No había cambios que guardar.',
            'changed' => array_keys($changes),
        ]);
    }

    /** GET /admin/audit?group=&admin=&page= */
    public function audit(): never
    {
        $group = Request::query('group');
        $result = AuditLog::latest(
            isset(AdminAudit::GROUPS[$group]) ? $group : null,
            (int) Request::query('admin') ?: null,
            $this->pageNumber(),
            40
        );
        Reply::ok(Present::admin($result['entries']), $this->nextPage($result['hasMore']) + [
            'groups' => array_map('t', AdminAudit::GROUPS),
            'actors' => Present::admin(AuditLog::actors()),
        ]);
    }

    private function begin(): array
    {
        $staff = $this->user();
        $key = (string) $staff['id'];
        Guard::rateLimit('admin_action', $key, 'Hiciste demasiadas acciones seguidas. Espera {min} min.');
        RateLimit::hit('admin_action', $key);
        return $staff;
    }

    private function community(int $id): array
    {
        $community = $id > 0 ? Community::findAny($id) : null;
        if ($community === null) {
            throw new ActionError('Esta comunidad ya no existe.', 404);
        }
        return $community;
    }

    private function reason(string $field = 'reason'): ?string
    {
        return Guard::singleLine(Input::str($field, false), (int) Config::get('app.limits.moderation_note', 255));
    }
}
