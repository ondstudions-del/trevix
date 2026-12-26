<?php
declare(strict_types=1);

namespace Trevix\Controllers\Admin;

use DomainException;
use Trevix\Core\ActionError;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Core\Session;
use Trevix\Models\EntityVerificationRequest;
use Trevix\Models\VerificationRequest;
use Trevix\Services\EntityVerificationService;
use Trevix\Services\VerificationService;

/** Verificación: aprobar o rechazar las solicitudes de verificado que llegan desde la app (solo administradores). */
final class VerificationController extends AdminController
{
    public function handle(): void
    {
        $this->guard('verification');
        if (Request::isPost()) {
            $this->act();
        }

        $type = $this->filter('type', ['users', 'entities']) ?? 'users';
        $status = $this->filter('status', array_keys(VerificationRequest::STATUSES)) ?? 'pending';
        $page = $this->pageNumber();
        $rules = VerificationService::rules();
        $userCounts = $this->staff() !== null ? VerificationRequest::counts() : array_fill_keys(array_keys(VerificationRequest::STATUSES), 0);
        $entityCounts = $this->staff() !== null ? EntityVerificationRequest::counts() : array_fill_keys(array_keys(EntityVerificationRequest::STATUSES), 0);

        $requests = [];
        $hasMore = false;
        if ($this->staff() !== null) {
            if ($type === 'entities') {
                $result = EntityVerificationRequest::adminList($status, $page, $this->perPage());
                $requests = $result['requests'];
                $hasMore = $result['hasMore'];
            } else {
                $result = VerificationRequest::adminList($status, $page, $this->perPage(), $rules['warning_days']);
                $requests = array_map(static fn (array $r) => $r + [
                    'now' => $status === 'pending'
                        ? VerificationService::eligibility(['id' => $r['user_id'], 'followers_count' => $r['current_followers']])
                        : null,
                ], $result['requests']);
                $hasMore = $result['hasMore'];
            }
        }
        $query = [
            'type'   => $type === 'users' ? null : $type,
            'status' => $status === 'pending' ? null : $status,
        ];

        $this->page('verification', 'verification', [
            'type'         => $type,
            'status'       => $status,
            'counts'       => $type === 'entities' ? $entityCounts : $userCounts,
            'userCounts'   => $userCounts,
            'entityCounts' => $entityCounts,
            'requests'     => $requests,
            'rules'        => $rules,
            'prevUrl'      => $page > 1 ? $this->sectionUrl('verification', $query + ['page' => $page - 1]) : null,
            'nextUrl'      => $hasMore ? $this->sectionUrl('verification', $query + ['page' => $page + 1]) : null,
        ]);
    }

    private function act(): never
    {
        $action = Request::text('action');
        $isEntity = in_array($action, ['approve_entity', 'reject_entity'], true);
        $fallback = $this->sectionUrl('verification', $isEntity ? ['type' => 'entities'] : []);
        $staff = $this->beginAction('admin', $fallback);
        $id = (int) Request::input('id', 0);
        try {
            switch ($action) {
                case 'approve':
                    $request = VerificationService::approve($staff, $id, $this->note());
                    Session::flash('success', t('Verificaste a {name}. Le avisamos.', ['name' => $request['full_name']]));
                    break;
                case 'reject':
                    VerificationService::reject($staff, $id, (string) $this->note('reason'));
                    Session::flash('success', 'Solicitud rechazada. Le avisamos con el motivo.');
                    break;
                case 'approve_entity':
                    EntityVerificationService::approve($staff, $id, $this->note());
                    Session::flash('success', 'Solicitud aprobada. Quedó verificado y le avisamos.');
                    break;
                case 'reject_entity':
                    EntityVerificationService::reject($staff, $id, (string) $this->note('reason'));
                    Session::flash('success', 'Solicitud rechazada. Le avisamos con el motivo.');
                    break;
                default:
                    Response::abort(400, 'Acción no válida.');
            }
        } catch (DomainException | ActionError $e) {
            Session::flash('error', $e->getMessage());
        }
        $this->redirectBack($fallback);
    }
}
