<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use Throwable;
use Trevix\Models\AuditLog;
use Trevix\Models\Follow;
use Trevix\Models\User;

/**
 * Herramientas de administración sobre seguidores: sumar seguidores a una cuenta y cuentas ancladas
 * (las que toda cuenta nueva sigue automáticamente al registrarse). Solo administradores.
 */
final class FollowerAdminService
{
    public const MAX_RANDOM = 1000;
    public const MAX_USERNAMES = 200;
    public const MAX_ANCHORED = 20;

    /**
     * Hace que las cuentas indicadas (por @usuario) y/o $random cuentas activas al azar sigan a $target.
     *
     * @param list<string> $usernames
     * @return array{added:int, skipped:int}
     */
    public static function addFollowers(array $actor, array $target, array $usernames, int $random): array
    {
        self::requireAdmin($actor);
        if (($target['status'] ?? '') !== 'active') {
            throw new DomainException('Solo se pueden sumar seguidores a cuentas activas.');
        }
        $targetId = (int) $target['id'];
        $names = [];
        foreach ($usernames as $name) {
            $name = mb_strtolower(trim(ltrim(trim((string) $name), '@')));
            if ($name !== '') {
                $names[$name] = true;
            }
        }
        $names = array_slice(array_keys($names), 0, self::MAX_USERNAMES);
        $random = max(0, min(self::MAX_RANDOM, $random));
        if ($names === [] && $random === 0) {
            throw new DomainException('Escribe al menos un @usuario o una cantidad de cuentas.');
        }

        $ids = $names !== [] ? Follow::activeIdsByUsername($names, $targetId) : [];
        if ($random > 0) {
            $ids = array_merge($ids, Follow::randomNonFollowerIds($targetId, $random, $ids));
        }
        $ids = array_values(array_unique($ids));
        $added = Follow::addFollowers($targetId, $ids);

        AuditLog::record((int) $actor['id'], 'user.followers_add', 'user', $targetId, array_filter([
            'username' => $target['username'],
            'added'    => $added,
            'named'    => $names !== [] ? implode(', ', array_slice($names, 0, 20)) : null,
            'random'   => $random ?: null,
        ], static fn ($v) => $v !== null && $v !== ''));

        return ['added' => $added, 'skipped' => max(0, count($names) + $random - $added)];
    }

    public static function anchor(array $actor, array $target): void
    {
        self::requireAdmin($actor);
        if (($target['status'] ?? '') !== 'active') {
            throw new DomainException('Solo se pueden anclar cuentas activas.');
        }
        if (Follow::isAnchored((int) $target['id'])) {
            return;
        }
        if (count(Follow::anchoredIds()) >= self::MAX_ANCHORED) {
            throw new DomainException(t('Puedes anclar hasta {n} cuentas.', ['n' => self::MAX_ANCHORED]));
        }
        Follow::setAnchored((int) $target['id'], (int) $actor['id'], true);
        AuditLog::record((int) $actor['id'], 'user.anchor', 'user', (int) $target['id'], ['username' => $target['username']]);
    }

    public static function unanchor(array $actor, array $target): void
    {
        self::requireAdmin($actor);
        if (!Follow::setAnchored((int) $target['id'], (int) $actor['id'], false)) {
            throw new DomainException('Esta cuenta no está anclada.');
        }
        AuditLog::record((int) $actor['id'], 'user.unanchor', 'user', (int) $target['id'], ['username' => $target['username']]);
    }

    /** La cuenta nueva sigue a las cuentas ancladas. Nunca rompe el registro. */
    public static function followAnchored(int $newUserId): void
    {
        try {
            foreach (Follow::anchoredIds() as $anchorId) {
                if ($anchorId !== $newUserId) {
                    Follow::addFollowers($anchorId, [$newUserId]);
                }
            }
        } catch (Throwable $e) {
            error_log('[Anchored] ' . $e->getMessage());
        }
    }

    private static function requireAdmin(array $actor): void
    {
        if (!Moderation::isAdmin($actor)) {
            throw new DomainException('Esta acción es exclusiva de los administradores.');
        }
    }
}
