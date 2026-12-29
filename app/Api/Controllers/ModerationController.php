<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Controllers\Admin\ContentController as AdminContent;
use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Core\Config;
use Trevix\Core\Request;
use Trevix\Models\AccountDeletion;
use Trevix\Models\AdminStats;
use Trevix\Models\Appeal;
use Trevix\Models\AuditLog;
use Trevix\Models\Support;
use Trevix\Models\Comment;
use Trevix\Models\Follow;
use Trevix\Models\GroupDeletion;
use Trevix\Models\Post;
use Trevix\Models\RateLimit;
use Trevix\Models\Report;
use Trevix\Models\User;
use Trevix\Models\VerificationRequest;
use Trevix\Models\Warning;
use Trevix\Services\AccountDeletionService;
use Trevix\Services\AdminBadges;
use Trevix\Services\AppealService;
use Trevix\Services\FollowerAdminService;
use Trevix\Services\GroupDeletionService;
use Trevix\Services\Guard;
use Trevix\Services\Moderation;
use DomainException;
use Trevix\Services\ReportDecision;
use Trevix\Services\VerificationService;

/**
 * Panel de moderación (moderadores y administradores): resumen, cola de reportes, contenido y cuentas.
 * Mismas reglas que el panel web: jerarquía de roles, límite de acciones y registro de auditoría.
 */
final class ModerationController extends ApiController
{
    /** GET /admin/dashboard */
    public function dashboard(): never
    {
        $staff = $this->user();
        $badges = AdminBadges::forStaff($staff);
        Reply::ok(Present::admin([
            'stats'        => AdminStats::overview(),
            'badges'       => $badges,
            'open_reports' => $badges['reports'],
            'reports'      => Report::targets('open', null, 1, 5)['targets'],
            'audit'        => Auth::hasRole('admin', $staff) ? AuditLog::latest(null, null, 1, 6)['entries'] : null,
            'pending_verifications' => Auth::hasRole('admin', $staff) ? $badges['verification'] : null,
        ]));
    }

    /** GET /admin/reports?status=open|resolved|dismissed&type=&page= */
    public function reports(): never
    {
        $status = Request::queryIn('status', array_keys(Report::STATUS_GROUPS), 'open');
        $type = Request::query('type');
        $result = Report::targets($status, isset(Report::TYPES[$type]) ? $type : null, $this->pageNumber(), $this->perPage());
        Reply::ok(Present::admin($result['targets']), $this->nextPage($result['hasMore']) + ['open_by_type' => Report::openCountsByType()]);
    }

    /** GET /admin/reports/{type}/{id} — reportes del objetivo, vista previa, medidas posibles e historial. */
    public function report(string $type, string $id): never
    {
        $staff = $this->user();
        $type = $this->reportType($type);
        $reports = Report::forTarget($type, (int) $id);
        if ($reports === []) {
            $this->notFound('Este reporte no existe.');
        }
        $preview = Report::preview($type, (int) $id);
        $pending = array_filter($reports, static fn (array $r) => in_array($r['status'], ['open', 'reviewing'], true));
        Reply::ok(Present::admin([
            'type'      => $type,
            'id'        => (int) $id,
            'preview'   => $preview,
            'reports'   => $reports,
            'pending'   => count($pending),
            'reviewing' => in_array('reviewing', array_column($pending, 'status'), true),
            'measures'  => $preview !== null ? ReportDecision::measures($staff, $type, $preview) : [],
            'durations' => ReportDecision::durations($staff),
            'history'   => AuditLog::forTarget($type, (int) $id),
        ]));
    }

    /** POST /admin/reports/{type}/{id}/take — marcar como «en revisión». */
    public function takeReports(string $type, string $id): never
    {
        $staff = $this->begin();
        Moderation::takeReports($staff, $this->reportType($type), (int) $id);
        Reply::ok(['message' => 'Marcaste estos reportes como "en revisión".']);
    }

    /** POST /admin/reports/{type}/{id}/dismiss {note?} */
    public function dismissReports(string $type, string $id): never
    {
        $staff = $this->begin();
        Moderation::closeReports($staff, $this->reportType($type), (int) $id, 'dismissed', $this->note());
        Reply::ok(['message' => 'Reportes descartados: el contenido se mantiene.']);
    }

    /** POST /admin/reports/{type}/{id}/resolve {measure, days?, note?} — medidas de GET /admin/reports/{type}/{id}. */
    public function resolveReports(string $type, string $id): never
    {
        $staff = $this->begin();
        $measure = Input::str('measure');
        $message = ReportDecision::resolve(
            $staff,
            $this->reportType($type),
            (int) $id,
            $measure !== '' ? $measure : 'none',
            Input::has('days') ? Input::int('days') : 7,
            $this->note()
        );
        Reply::ok(['message' => $message]);
    }

    /** GET /admin/posts?q=&status=published|hidden&page= */
    public function posts(): never
    {
        $status = Request::query('status');
        $result = Post::adminList(
            mb_substr(Request::query('q'), 0, 100),
            isset(AdminContent::POST_STATUSES[$status]) ? $status : null,
            $this->pageNumber(),
            $this->perPage()
        );
        Reply::ok(Present::admin($result['posts']), $this->nextPage($result['hasMore']));
    }

    /** GET /admin/comments?q=&page= */
    public function comments(): never
    {
        $result = Comment::adminList(mb_substr(Request::query('q'), 0, 100), $this->pageNumber(), $this->perPage());
        Reply::ok(Present::admin($result['comments']), $this->nextPage($result['hasMore']));
    }

    /** POST /admin/posts/{id}/hide · /restore {note?} */
    public function postAction(string $id, string $action): never
    {
        $staff = $this->begin();
        $target = Report::preview('post', (int) $id) ?? throw new ActionError('La publicación ya no existe.', 404);
        if ($action === 'hide') {
            Moderation::hidePost($staff, $target, $this->note());
            Reply::ok(['message' => 'Publicación ocultada: ya no aparece en TREVIX.']);
        }
        Moderation::restorePost($staff, $target, $this->note());
        Reply::ok(['message' => 'Publicación restaurada.']);
    }

    /** POST|DELETE /admin/posts/{id}/feature — destacar (solo administradores). */
    public function feature(string $id, bool $feature): never
    {
        Moderation::featurePost($this->begin(), (int) $id, $feature);
        Reply::ok([
            'featured' => $feature,
            'message'  => $feature ? 'Publicación destacada.' : 'La publicación ya no está destacada.',
        ]);
    }

    /** DELETE /admin/posts/{id} {note?} */
    public function deletePost(string $id): never
    {
        $staff = $this->begin();
        $target = Report::preview('post', (int) $id) ?? throw new ActionError('La publicación ya no existe.', 404);
        Moderation::deletePost($staff, $target, $this->note());
        Reply::ok(['message' => 'Publicación eliminada definitivamente.']);
    }

    /**
     * POST /admin/posts/{id}/adult {label: adult|explicit|none}
     * Marca la publicación como +18 o contenido explícito (moderadores).
     */
    public function postAdult(string $id): never
    {
        $staff = $this->begin();
        $target = Report::preview('post', (int) $id) ?? throw new ActionError('La publicación ya no existe.', 404);
        $label = Input::str('label');
        if ($label === '' && Input::has('on')) {
            $label = Input::bool('on') ? 'adult' : 'none';
        }
        $label = match ($label) {
            'adult', 'explicit' => $label,
            default => null,
        };
        Moderation::setPostAdult($staff, $target, $label);
        Reply::ok([
            'is_adult'    => $label !== null,
            'adult_label' => $label,
            'message'     => $label === 'explicit'
                ? 'Publicación marcada como contenido explícito.'
                : ($label === 'adult' ? 'Publicación marcada como +18.' : 'Se quitó la marca +18 de la publicación.'),
        ]);
    }

    /**
     * POST /admin/users/{id}/adult {label: adult|explicit|none}
     * Marca el perfil como +18 o contenido explícito (moderadores).
     */
    public function userAdult(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $label = Input::str('label');
        if ($label === '' && Input::has('on')) {
            $label = Input::bool('on') ? 'adult' : 'none';
        }
        $label = match ($label) {
            'adult', 'explicit' => $label,
            default => null,
        };
        Moderation::setUserAdult($staff, $target, $label);
        Reply::ok([
            'is_adult'    => $label !== null,
            'adult_label' => $label,
            'message'     => $label === 'explicit'
                ? t('Perfil de @{username} marcado como contenido explícito.', ['username' => $target['username']])
                : ($label === 'adult'
                    ? t('Perfil de @{username} marcado como +18.', ['username' => $target['username']])
                    : t('Se quitó la marca +18 del perfil de @{username}.', ['username' => $target['username']])),
        ]);
    }

    /** DELETE /admin/comments/{id} {note?} */
    public function deleteComment(string $id): never
    {
        $staff = $this->begin();
        $target = Report::preview('comment', (int) $id);
        if ($target === null || $target['status'] !== 'published') {
            throw new ActionError('El comentario ya no existe.', 404);
        }
        Moderation::deleteComment($staff, $target, $this->note());
        Reply::ok(['message' => 'Comentario eliminado.']);
    }

    /** GET /admin/users?q=&role=&status=&page= */
    public function users(): never
    {
        $role = Request::query('role');
        $status = Request::query('status');
        $result = User::adminList(
            mb_substr(Request::query('q'), 0, 100),
            isset(User::ROLE_LABELS[$role]) ? $role : null,
            isset(User::STATUS_LABELS[$status]) || $status === 'restricted' ? $status : null,
            $this->pageNumber(),
            $this->perPage()
        );
        Reply::ok(Present::admin($result['users']), $this->nextPage($result['hasMore']));
    }

    /** GET /admin/users/{id} */
    public function showUser(string $id): never
    {
        $staff = $this->user();
        $target = User::findForAdmin((int) $id) ?? throw new ActionError('Esta cuenta no existe.', 404);
        Reply::ok(Present::admin([
            'user'         => $target,
            'can_act'      => Moderation::canActOnUser($staff, $target),
            'is_self'      => (int) $staff['id'] === (int) $target['id'],
            'open_reports' => Report::openAgainstUser((int) $id),
            'posts'        => Post::adminList('@' . $target['username'], null, 1, 5)['posts'],
            'history'      => AuditLog::forTarget('user', (int) $id),
            'durations'    => ReportDecision::durations($staff),
            'warnings'     => Warning::forUser((int) $id, true),
            'can_review'   => $target['status'] === 'pending_deletion' && AccountDeletionService::canReview($staff, (int) $id),
            'deletion_access' => $target['status'] === 'pending_deletion' ? AccountDeletion::accessLog((int) $id) : [],
            'is_anchored'  => Follow::isAnchored((int) $id),
        ]));
    }

    /** POST /admin/users/{id}/followers {usernames: string[]|string, count: int} — solo administradores. */
    public function addFollowers(string $id): never
    {
        $staff = $this->begin();
        $target = User::findForAdmin((int) $id) ?? throw new ActionError('Esta cuenta no existe.', 404);
        $usernames = Input::has('usernames') ? Input::raw('usernames') : [];
        if (is_string($usernames)) {
            $usernames = preg_split('/[\s,;]+/u', $usernames) ?: [];
        }
        $result = $this->domain(static fn () => FollowerAdminService::addFollowers($staff, $target, is_array($usernames) ? $usernames : [], Input::int('count')));
        Reply::ok($result + [
            'message' => t('Sumamos {n} seguidores a @{username}.', ['n' => $result['added'], 'username' => $target['username']]),
        ]);
    }

    /** POST|DELETE /admin/users/{id}/anchor — cuenta anclada: las cuentas nuevas la siguen al registrarse. */
    public function anchor(string $id): never
    {
        $staff = $this->begin();
        $target = User::findForAdmin((int) $id) ?? throw new ActionError('Esta cuenta no existe.', 404);
        if (Request::method() === 'DELETE') {
            $this->domain(static fn () => FollowerAdminService::unanchor($staff, $target));
            Reply::ok(['anchored' => false, 'message' => t('@{username} ya no está anclada.', ['username' => $target['username']])]);
        }
        $this->domain(static fn () => FollowerAdminService::anchor($staff, $target));
        Reply::ok(['anchored' => true, 'message' => t('@{username} anclada: las cuentas nuevas la seguirán.', ['username' => $target['username']])]);
    }

    /** GET /admin/anchored — cuentas ancladas. */
    public function anchored(): never
    {
        Reply::ok(array_map(
            static fn (array $u): array => Present::user($u) + ['anchored_at' => $u['anchored_at'], 'anchored_by' => $u['anchored_by']],
            Follow::anchoredList()
        ), ['max' => FollowerAdminService::MAX_ANCHORED]);
    }

    /** GET /admin/deletions?filter=all|hold — cuentas en fase de eliminación (la que se borra antes primero). */
    public function deletions(): never
    {
        AccountDeletionService::purgeDueLater();
        $filter = Request::queryIn('filter', ['all', 'hold'], 'all');
        $result = AccountDeletion::pendingList($filter, $this->pageNumber(), $this->perPage());
        Reply::ok(Present::admin($result['users']), $this->nextPage($result['hasMore']) + [
            'total'      => AccountDeletion::pendingCount(),
            'grace_days' => AccountDeletionService::GRACE_DAYS,
        ]);
    }

    /** GET /admin/group-deletions?status=pending|resolved&page= */
    public function groupDeletions(): never
    {
        $status = Request::queryIn('status', ['pending', 'resolved'], 'pending');
        $result = GroupDeletion::list($status, $this->pageNumber(), $this->perPage());
        Reply::ok(array_map([GroupDeletionService::class, 'summary'], $result['items']), $this->nextPage($result['hasMore']) + [
            'pending' => GroupDeletion::pendingCount(),
        ]);
    }

    /** GET /admin/group-deletions/{id} — grupo en revisión y su equipo. */
    public function groupDeletion(string $id): never
    {
        Reply::ok(GroupDeletionService::detail($this->user(), GroupDeletionService::find((int) $id)));
    }

    /** GET /admin/group-deletions/{id}/messages?before=&media=1 — contenido del grupo en revisión. */
    public function groupDeletionMessages(string $id): never
    {
        $review = GroupDeletionService::find((int) $id);
        $before = max(0, (int) Request::query('before'));
        $page = GroupDeletionService::messages($review, $before, Request::query('media') === '1');
        if ($before === 0) {
            AuditLog::record($this->uid(), 'group.review', 'group', (int) $review['group_id'], ['name' => (string) $review['title']]);
        }
        Reply::ok($page['messages'], ['before' => $page['before']]);
    }

    /** GET /admin/group-deletions/{id}/media/{id2} — archivo protegido o cifrado de un mensaje del grupo. */
    public function groupDeletionMedia(string $id, string $messageId): never
    {
        $file = GroupDeletionService::media(GroupDeletionService::find((int) $id), (int) $messageId);
        while (ob_get_level() > 0) {
            ob_end_clean();
        }
        header('Content-Type: ' . $file['mime']);
        header('Content-Length: ' . (string) filesize($file['path']));
        header('Cache-Control: private, no-store');
        header('X-Content-Type-Options: nosniff');
        readfile($file['path']);
        if (!empty($file['temp'])) {
            @unlink($file['path']);
        }
        exit;
    }

    /** POST /admin/group-deletions/{id}/resolve {decision: clean|restrict|suspend|delete, category?, reason?, parts?, hours?, days?} */
    public function resolveGroupDeletion(string $id): never
    {
        $staff = $this->begin();
        $review = GroupDeletionService::find((int) $id);
        $decision = Input::str('decision');
        $parts = Input::raw('parts');
        $result = $this->domain(static fn () => GroupDeletionService::resolve(
            $staff,
            $review,
            $decision,
            Input::str('category'),
            (string) Guard::singleLine(Input::str('reason', false), (int) Config::get('app.limits.moderation_note', 255)),
            is_array($parts) ? array_values(array_filter($parts, 'is_string')) : [],
            Input::int('hours'),
            Input::int('days')
        ));
        $message = match (true) {
            $decision === 'clean'  => t('Grupo eliminado sin sanciones.'),
            $result['skipped'] > 0 => t('Grupo eliminado. Cuentas sancionadas: {n}. Omitidas: {skipped}.', ['n' => $result['sanctioned'], 'skipped' => $result['skipped']]),
            default                => t('Grupo eliminado. Cuentas sancionadas: {n}.', ['n' => $result['sanctioned']]),
        };
        Reply::ok(['message' => $message] + $result);
    }

    /** POST /admin/users/{id}/delete {reason} — la cuenta entra en fase de eliminación (30 días). */
    public function deleteUser(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        Reply::ok(['message' => $this->domain(static fn () => AccountDeletionService::requestByStaff($staff, $target, (string) Input::str('reason', false)))]);
    }

    /** POST /admin/users/{id}/restore {note?} — cancela la eliminación. */
    public function restoreUser(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $note = $this->note();
        Reply::ok(['message' => $this->domain(static fn () => AccountDeletionService::restoreByStaff($staff, $target, $note))]);
    }

    /** POST|DELETE /admin/users/{id}/legal-hold {reason} — retención legal (solo administradores). */
    public function legalHold(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $reason = Request::method() === 'DELETE' ? null : (string) $this->note('reason');
        Reply::ok(['message' => $this->domain(static fn () => AccountDeletionService::setHold($staff, $target, $reason))]);
    }

    /** POST /admin/users/{id}/review-code {purpose?} — código de verificador (se muestra una sola vez). */
    public function reviewCode(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $purpose = $this->note('purpose');
        $code = $this->domain(static fn () => AccountDeletionService::createCode($staff, $target, $purpose));
        Reply::ok([
            'code'       => $code['code'],
            'expires_at' => Present::date($code['expires_at']),
            'hours'      => AccountDeletionService::CODE_HOURS,
            'message'    => t('Entrega este código al verificador. Vale {n} horas y un solo uso.', ['n' => AccountDeletionService::CODE_HOURS]),
        ], [], 201);
    }

    /** POST /admin/review/redeem {code} — el verificador entra a la revisión de la cuenta. */
    public function redeemReview(): never
    {
        $staff = $this->begin();
        $userId = $this->domain(static fn () => AccountDeletionService::redeemCode($staff, Input::str('code')));
        Reply::ok([
            'user_id' => $userId,
            'hours'   => AccountDeletionService::REVIEW_HOURS,
            'message' => t('Acceso de verificador activo durante {n} horas. Queda registrado.', ['n' => AccountDeletionService::REVIEW_HOURS]),
        ]);
    }

    /** GET /admin/users/{id}/review — contenido de la cuenta para el verificador (solo lectura). */
    public function review(string $id): never
    {
        Reply::ok(Present::admin(AccountDeletionService::review($this->user(), (int) $id)));
    }

    /**
     * @template T
     * @param callable(): T $fn
     * @return T
     */
    private function domain(callable $fn): mixed
    {
        try {
            return $fn();
        } catch (DomainException $e) {
            throw new ActionError($e->getMessage(), 409);
        }
    }

    /** POST /admin/users/{id}/suspend {days: 0 = sin fecha de fin, reason} — cierra sus sesiones web y de la app. */
    public function suspend(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $days = Input::has('days') ? Input::int('days') : 7;
        Moderation::suspendUser($staff, $target, $days > 0 ? $days : null, (string) $this->note('reason'));
        Reply::ok(['message' => t('Cuenta de @{username} suspendida. Sus sesiones abiertas se cerraron.', ['username' => $target['username']])]);
    }

    /** POST /admin/users/{id}/unsuspend {note?} */
    public function unsuspend(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        Moderation::unsuspendUser($staff, $target, $this->note());
        Reply::ok(['message' => t('Suspensión levantada: @{username} ya puede entrar.', ['username' => $target['username']])]);
    }

    /** PUT /admin/users/{id}/role {role: user|moderator|admin} (solo administradores). */
    public function role(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $role = Input::str('role');
        Moderation::setRole($staff, $target, $role);
        Reply::ok(['message' => t('Rol actualizado a {role}.', ['role' => t(User::ROLE_LABELS[$role] ?? $role)])]);
    }

    /** POST|DELETE /admin/users/{id}/verification — insignia de verificación. */
    public function verification(string $id): never
    {
        $staff = $this->begin();
        $verify = Request::method() !== 'DELETE';
        Moderation::setVerified($staff, $this->target((int) $id), $verify);
        Reply::ok(['message' => $verify ? 'Insignia de verificación añadida.' : 'Insignia de verificación retirada.']);
    }

    /** POST /admin/users/{id}/warn {reason} — advertencia con aviso a la persona. */
    public function warn(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        Moderation::warnUser($staff, $target, (string) $this->note('reason'));
        Reply::ok(['message' => t('Advertimos a @{username}. Le llegó un aviso con el motivo.', ['username' => $target['username']])]);
    }

    /**
     * POST /admin/users/{id}/restrict
     * {hours|days, reason, parts: string[]} — restricción parcial sin echar de la cuenta.
     */
    public function restrict(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        $hours = Input::has('hours') ? Input::int('hours') : 0;
        if ($hours < 1 && Input::has('days')) {
            $hours = Input::int('days') * 24;
        }
        $parts = Input::has('parts') ? (array) Input::raw('parts') : [];
        if ($parts === [] && is_string(Input::str('parts'))) {
            $parts = array_filter(array_map('trim', explode(',', Input::str('parts'))));
        }
        Moderation::restrictUser($staff, $target, max(1, $hours), (string) $this->note('reason'), $parts);
        Reply::ok(['message' => t('Restringimos la cuenta de @{username}.', ['username' => $target['username']])]);
    }

    /** POST /admin/users/{id}/unrestrict {note?} */
    public function unrestrict(string $id): never
    {
        $staff = $this->begin();
        $target = $this->target((int) $id);
        Moderation::clearRestriction($staff, $target, $this->note());
        Reply::ok(['message' => t('Levantamos la restricción de @{username}.', ['username' => $target['username']])]);
    }

    /** DELETE /admin/warnings/{id} {note?} — retirar una advertencia. */
    public function revokeWarning(string $id): never
    {
        Moderation::revokeWarning($this->begin(), (int) $id, $this->note());
        Reply::ok(['message' => 'Advertencia retirada.']);
    }

    /** GET /admin/verification?status=pending|approved|rejected|cancelled&page= (solo administradores) */
    public function verifications(): never
    {
        $status = Request::queryIn('status', array_keys(VerificationRequest::STATUSES), 'pending');
        $rules = VerificationService::rules();
        $result = VerificationRequest::adminList($status, $this->pageNumber(), $this->perPage(), $rules['warning_days']);
        $rows = array_map(static function (array $r) use ($status): array {
            $now = $status === 'pending'
                ? VerificationService::eligibility(['id' => $r['user_id'], 'followers_count' => $r['current_followers']])
                : null;
            return $r + [
                'category_label' => t(VerificationRequest::CATEGORIES[$r['category']] ?? $r['category']),
                'eligible_now'   => $now['eligible'] ?? null,
                'checks_now'     => $now['checks'] ?? null,
            ];
        }, $result['requests']);
        Reply::ok(Present::admin($rows), $this->nextPage($result['hasMore']) + ['counts' => VerificationRequest::counts(), 'rules' => $rules]);
    }

    /** POST /admin/verification/{id}/approve {note?} — pone la insignia y avisa. */
    public function approveVerification(string $id): never
    {
        $request = VerificationService::approve($this->begin(), (int) $id, $this->note());
        Reply::ok(['message' => t('Verificaste a {name}. Le avisamos.', ['name' => $request['full_name']])]);
    }

    /** POST /admin/verification/{id}/reject {reason} — la persona ve el motivo. */
    public function rejectVerification(string $id): never
    {
        VerificationService::reject($this->begin(), (int) $id, (string) $this->note('reason'));
        Reply::ok(['message' => 'Solicitud rechazada. Le avisamos con el motivo.']);
    }

    /** GET /admin/entity-verification — solicitudes de verificado de comunidades y grupos. */
    public function entityVerifications(): never
    {
        $status = Request::queryIn('status', array_keys(\Trevix\Models\EntityVerificationRequest::STATUSES), 'pending');
        $result = \Trevix\Models\EntityVerificationRequest::adminList($status, $this->pageNumber(), $this->perPage());
        Reply::ok(
            Present::admin($result['requests']),
            $this->nextPage($result['hasMore']) + ['counts' => \Trevix\Models\EntityVerificationRequest::counts()]
        );
    }

    /** POST /admin/entity-verification/{id}/approve {note?} */
    public function approveEntityVerification(string $id): never
    {
        \Trevix\Services\EntityVerificationService::approve($this->begin(), (int) $id, $this->note());
        Reply::ok(['message' => 'Solicitud aprobada. La insignia ya está activa.']);
    }

    /** POST /admin/entity-verification/{id}/reject {reason} */
    public function rejectEntityVerification(string $id): never
    {
        \Trevix\Services\EntityVerificationService::reject($this->begin(), (int) $id, (string) $this->note('reason'));
        Reply::ok(['message' => 'Solicitud rechazada. Avisamos al administrador.']);
    }

    /** Escritura: límite de acciones del panel por persona (el mismo que en la web). */
    private function begin(): array
    {
        $staff = $this->user();
        $key = (string) $staff['id'];
        Guard::rateLimit('admin_action', $key, 'Hiciste demasiadas acciones seguidas. Espera {min} min.');
        RateLimit::hit('admin_action', $key);
        return $staff;
    }

    private function target(int $id): array
    {
        $target = $id > 0 ? User::findForAdmin($id) : null;
        if ($target === null) {
            throw new ActionError('Esta cuenta ya no existe.', 404);
        }
        return $target;
    }

    private function reportType(string $type): string
    {
        if (!isset(Report::TYPES[$type])) {
            throw new ActionError('Tipo de reporte no válido.', 400);
        }
        return $type;
    }

    private function note(string $field = 'note'): ?string
    {
        return Guard::singleLine(Input::str($field, false), (int) Config::get('app.limits.moderation_note', 255));
    }

    private function perPage(): int
    {
        return $this->limit('admin_page', 25);
    }

    /** GET /admin/appeals?status=pending|accepted|rejected&page= */
    public function appeals(): never
    {
        $status = Request::queryIn('status', array_keys(Appeal::STATUSES), 'pending');
        $result = Appeal::adminList($status, $this->pageNumber(), $this->perPage());
        Reply::ok(Present::admin($result['appeals']), $this->nextPage($result['hasMore']));
    }

    /** POST /admin/appeals/{id}/accept | reject {note?|reason?} */
    public function appealResolve(string $id, string $action): never
    {
        $staff = $this->begin();
        $note = $this->note('note') ?? $this->note('reason');
        try {
            $message = AppealService::resolve($staff, (int) $id, $action === 'accept', $note);
        } catch (DomainException $e) {
            throw new ActionError($e->getMessage(), 409);
        }
        Reply::ok(['message' => $message]);
    }

    /** GET /admin/support?status=open|closed&category=&page= */
    public function supportTickets(): never
    {
        $status = Request::queryIn('status', array_keys(Support::STATUSES), 'open');
        $category = Request::query('category');
        $categories = array_keys(Support::CATEGORIES);
        $result = Support::adminList(
            $status,
            $category !== null && in_array($category, $categories, true) ? $category : null,
            $this->pageNumber(),
            $this->perPage()
        );
        Reply::ok(Present::admin($result['tickets']), $this->nextPage($result['hasMore']) + [
            'counts' => Present::admin(Support::counts()),
        ]);
    }

    /** POST /admin/support/{id}/close | reopen */
    public function supportTicket(string $id, string $action): never
    {
        $staff = $this->begin();
        $tid = (int) $id;
        $ticket = Support::findTicket($tid) ?? throw new ActionError('Esta solicitud ya no existe.', 404);
        $ok = match ($action) {
            'close' => Support::close($tid, (int) $staff['id']),
            'reopen' => Support::reopen($tid),
            default => throw new ActionError('Acción no válida.', 400),
        };
        if (!$ok) {
            throw new ActionError('No se pudo actualizar la solicitud.', 409);
        }
        AuditLog::record((int) $staff['id'], $action === 'close' ? 'support.close' : 'support.reopen', 'support_ticket', $tid, [
            'user_id' => (int) $ticket['user_id'],
        ]);
        Reply::ok(['message' => $action === 'close' ? 'Solicitud cerrada.' : 'Solicitud reabierta.']);
    }
}
