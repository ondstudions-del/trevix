<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\ActionError;
use Trevix\Models\Community;
use Trevix\Models\EntityVerificationRequest;
use Trevix\Models\Group;
use Trevix\Models\Notification;
use Trevix\Models\RateLimit;

/** Solicitudes de verificado de comunidades y grupos. */
final class EntityVerificationService
{
    public static function present(?array $row, bool $verified = false): array
    {
        if ($verified) {
            return ['verified' => true, 'status' => 'approved', 'can_apply' => false, 'request' => null];
        }
        if ($row === null) {
            return ['verified' => false, 'status' => null, 'can_apply' => true, 'request' => null];
        }
        $status = (string) $row['status'];
        return [
            'verified'  => false,
            'status'    => $status,
            'can_apply' => in_array($status, ['rejected', 'cancelled'], true),
            'request'   => [
                'id'            => (int) $row['id'],
                'status'        => $status,
                'note'          => $row['note'] ?? null,
                'decision_note' => $row['decision_note'] ?? null,
                'created_at'    => $row['created_at'] ?? null,
                'reviewed_at'   => $row['reviewed_at'] ?? null,
            ],
        ];
    }

    public static function statusForCommunity(array $community): array
    {
        $verified = !empty($community['is_verified']);
        $latest = EntityVerificationRequest::latest('community', (int) $community['id']);
        return self::present($latest, $verified);
    }

    public static function statusForGroup(array $group): array
    {
        $verified = !empty($group['is_verified']);
        $latest = EntityVerificationRequest::latest('group', (int) $group['id']);
        return self::present($latest, $verified);
    }

    public static function requestCommunity(int $uid, array $community, ?string $note): array
    {
        self::requireOwnerCommunity($community);
        return self::request('community', (int) $community['id'], $uid, $note, !empty($community['is_verified']));
    }

    public static function requestGroup(int $uid, array $group, ?string $note): array
    {
        if (($group['viewer_role'] ?? '') !== 'owner') {
            throw new ActionError('Solo el administrador principal del grupo puede pedir la verificación.', 403);
        }
        return self::request('group', (int) $group['id'], $uid, $note, !empty($group['is_verified']));
    }

    public static function cancelCommunity(int $uid, array $community): array
    {
        self::requireOwnerCommunity($community);
        EntityVerificationRequest::cancelPending('community', (int) $community['id']);
        return self::statusForCommunity($community);
    }

    public static function cancelGroup(int $uid, array $group): array
    {
        if (($group['viewer_role'] ?? '') !== 'owner') {
            throw new ActionError('Solo el administrador principal del grupo puede cancelar la solicitud.', 403);
        }
        EntityVerificationRequest::cancelPending('group', (int) $group['id']);
        return self::statusForGroup($group);
    }

    /**
     * @return array{verified:bool,status:?string,can_apply:bool,request:?array}
     */
    private static function request(string $type, int $subjectId, int $uid, ?string $note, bool $verified): array
    {
        if ($verified) {
            throw new ActionError('Ya está verificado.', 409);
        }
        Guard::rateLimit('entity_verification', 'user:' . $uid, 'Espera un momento antes de volver a pedir la verificación.');
        RateLimit::hit('entity_verification', 'user:' . $uid);

        $latest = EntityVerificationRequest::latest($type, $subjectId);
        if ($latest !== null && ($latest['status'] ?? '') === 'pending') {
            throw new ActionError('Ya hay una solicitud en revisión.', 409);
        }

        $clean = $note !== null && $note !== '' ? mb_substr(Guard::cleanText($note), 0, 500) : null;
        $id = EntityVerificationRequest::create($type, $subjectId, $uid, $clean !== '' ? $clean : null);
        $row = EntityVerificationRequest::find($id);
        return self::present($row, false);
    }

    private static function requireOwnerCommunity(array $community): void
    {
        $access = CommunityService::access($community);
        if (!$access['owner']) {
            throw new ActionError('Solo el administrador principal de la comunidad puede pedir la verificación.', 403);
        }
    }

    public static function approve(array $staff, int $requestId, ?string $note = null): void
    {
        $row = EntityVerificationRequest::find($requestId);
        if ($row === null || ($row['status'] ?? '') !== 'pending') {
            throw new ActionError('Esa solicitud ya no está pendiente.', 404);
        }
        $type = (string) $row['subject_type'];
        $subjectId = (int) $row['subject_id'];
        $clean = $note !== null && $note !== '' ? mb_substr(Guard::cleanText($note), 0, 255) : null;

        if ($type === 'community') {
            if (!Community::setVerified($subjectId, true)) {
                throw new ActionError('No se pudo verificar la comunidad.', 409);
            }
        } elseif ($type === 'group') {
            if (!Group::setVerified($subjectId, true)) {
                throw new ActionError('No se pudo verificar el grupo.', 409);
            }
        } else {
            throw new ActionError('Tipo de solicitud no válido.', 400);
        }

        EntityVerificationRequest::decide($requestId, 'approved', (int) $staff['id'], $clean);
        Notification::notifySystem((int) $row['requester_id'], 'entity_verification_approved', $requestId);
    }

    public static function reject(array $staff, int $requestId, string $reason): void
    {
        $row = EntityVerificationRequest::find($requestId);
        if ($row === null || ($row['status'] ?? '') !== 'pending') {
            throw new ActionError('Esa solicitud ya no está pendiente.', 404);
        }
        $reason = mb_substr(Guard::cleanText($reason), 0, 255);
        if ($reason === '') {
            throw ActionError::field('reason', 'Escribe el motivo del rechazo.');
        }
        EntityVerificationRequest::decide($requestId, 'rejected', (int) $staff['id'], $reason);
        Notification::notifySystem((int) $row['requester_id'], 'entity_verification_rejected', $requestId);
    }
}
