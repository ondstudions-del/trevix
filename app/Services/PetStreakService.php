<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Api\Present;
use Trevix\Core\ActionError;
use Trevix\Models\Conversation;
use Trevix\Models\ConversationPet;

/** Rachas con mascota: invitación, actividad diaria, misiones y activos 3D. */
final class PetStreakService
{
    public const ASSET_VERSION = 2;

    private const MISSIONS = [
        'messages_5'   => ['goal' => 5, 'points' => 4, 'label' => 'Envíen 5 mensajes en el chat'],
        'daily_pair'   => ['goal' => 1, 'points' => 1, 'label' => 'Envíense al menos un mensaje entre ustedes'],
        'media_1'      => ['goal' => 1, 'points' => 4, 'label' => 'Envíense fotos o videos entre ustedes'],
        'shared_posts' => ['goal' => 2, 'points' => 2, 'label' => 'Compartan 2 publicaciones en el chat'],
    ];

    public static function today(): string
    {
        return gmdate('Y-m-d');
    }

    public static function assets(): array
    {
        $root = dirname(__DIR__, 2) . '/assets/pets/';
        $items = [
            ['key' => 'dragon_egg', 'file' => 'dragon-egg.glb', 'mime' => 'model/gltf-binary'],
            ['key' => 'baby_dragon', 'file' => 'baby-dragon.glb', 'mime' => 'model/gltf-binary'],
            // JSON Lottie (el .lottie es zip; la app usa JSON para ColorFilter morado).
            ['key' => 'streak_fire', 'file' => 'streak-fire.json', 'mime' => 'application/json'],
        ];
        $out = [];
        foreach ($items as $item) {
            $path = $root . $item['file'];
            if (!is_file($path)) {
                continue;
            }
            $rel = 'assets/pets/' . $item['file'];
            $out[] = [
                'key'    => $item['key'],
                'url'    => Present::file($rel),
                'mime'   => $item['mime'],
                'bytes'  => filesize($path),
                'sha256' => hash_file('sha256', $path),
            ];
        }
        return [
            'version' => self::ASSET_VERSION,
            'assets'  => $out,
        ];
    }

    public static function touch(int $conversationId, int $viewerId): ?array
    {
        if (!ConversationPet::isDirectConversation($conversationId)) {
            return null;
        }
        ConversationPet::ensureInvite($conversationId, $viewerId);
        return self::present($conversationId, $viewerId);
    }

    public static function present(int $conversationId, int $viewerId): ?array
    {
        $pet = ConversationPet::row($conversationId);
        if ($pet === null) {
            return null;
        }
        $me = ConversationPet::member($conversationId, $viewerId);
        if ($me === null) {
            return null;
        }
        $members = ConversationPet::members($conversationId);
        $partnerAccepted = false;
        foreach ($members as $m) {
            if ((int) $m['user_id'] !== $viewerId && $m['accepted_at'] !== null) {
                $partnerAccepted = true;
                break;
            }
        }
        $level = max(1, (int) $pet['growth_level']);
        $growthNext = $level * 100;
        $today = self::today();
        $missions = [];
        foreach (self::MISSIONS as $key => $def) {
            $row = ConversationPet::missionRow($conversationId, $today, $key);
            $progress = (int) ($row['progress'] ?? 0);
            $goal = (int) ($row['goal'] ?? $def['goal']);
            $missions[] = [
                'key'       => $key,
                'label'     => t($def['label']),
                'points'    => $def['points'],
                'progress'  => $progress,
                'goal'      => $goal,
                'completed' => $row !== null && $row['completed_at'] !== null,
            ];
        }
        return [
            'status'            => (string) $pet['status'],
            'stage'             => (string) $pet['stage'],
            'streak_days'       => (int) $pet['streak_days'],
            'pet_name'          => $pet['pet_name'],
            'growth_points'     => (int) $pet['growth_points'],
            'growth_level'      => $level,
            'growth_next'       => $growthNext,
            'my_accepted'       => $me['accepted_at'] !== null,
            'partner_accepted'  => $partnerAccepted,
            'pet_hidden'           => (bool) $me['pet_hidden'],
            'pet_attention_push'   => !isset($me['pet_attention_push']) || (int) $me['pet_attention_push'] === 1,
            'my_active_on'         => $me['active_on'] ?? null,
            'hatched_at'           => Present::date($pet['hatched_at']),
            'assets_version'       => self::ASSET_VERSION,
            'missions'             => $missions,
            'attention_tips'       => ($pet['status'] ?? '') === 'active' ? PetAttentionPushService::tipsForApp() : [],
        ];
    }

    public static function accept(int $conversationId, int $userId): array
    {
        self::assertDirectMember($conversationId, $userId);
        if (ConversationPet::row($conversationId) === null) {
            ConversationPet::ensureInvite($conversationId, $userId);
        }
        ConversationPet::setAccepted($conversationId, $userId);
        ConversationPet::activateIfReady($conversationId);
        $pet = ConversationPet::row($conversationId);
        if ($pet !== null && $pet['status'] === 'active') {
            Conversation::notice($conversationId, $userId, 'pet:active');
        }
        return self::present($conversationId, $userId) ?? [];
    }

    public static function decline(int $conversationId, int $userId): array
    {
        self::assertDirectMember($conversationId, $userId);
        ConversationPet::setDeclined($conversationId, $userId);
        return self::present($conversationId, $userId) ?? [];
    }

    /** Crea o reabre la invitación (p. ej. desde el teclado › Mascota). */
    public static function invite(int $conversationId, int $userId): array
    {
        self::assertDirectMember($conversationId, $userId);
        $row = ConversationPet::ensureInviteOrReopen($conversationId, $userId);
        if ($row === null) {
            throw new ActionError('No se pudo crear la invitación de mascota en este chat.', 422);
        }
        return self::present($conversationId, $userId) ?? [];
    }

    /** @param array{shared_post?:bool, has_media?:bool} $flags */
    public static function onMessage(int $conversationId, int $senderId, array $flags = []): void
    {
        if (!ConversationPet::isDirectConversation($conversationId)) {
            return;
        }
        $pet = ConversationPet::row($conversationId);
        if ($pet === null) {
            // Al escribirse en un DM se crea la invitación (no solo al abrir el chat vacío).
            ConversationPet::ensureInvite($conversationId, $senderId);
            return;
        }
        if ($pet['status'] !== 'active') {
            return;
        }
        $today = self::today();
        ConversationPet::markActiveDay($conversationId, $senderId, $today);
        self::bumpMissionAndReward($conversationId, $today, 'messages_5');
        if (!empty($flags['has_media'])) {
            self::bumpMissionAndReward($conversationId, $today, 'media_1');
        }
        if (!empty($flags['shared_post'])) {
            self::bumpMissionAndReward($conversationId, $today, 'shared_posts');
        }
        if (ConversationPet::bothActiveToday($conversationId, $today)) {
            self::bumpMissionAndReward($conversationId, $today, 'daily_pair');
            ConversationPet::updateStreak($conversationId, $today);
        }
    }

    private static function bumpMissionAndReward(int $conversationId, string $date, string $key): void
    {
        $def = self::MISSIONS[$key] ?? null;
        if ($def === null) {
            return;
        }
        $before = ConversationPet::missionRow($conversationId, $date, $key);
        ConversationPet::bumpMission($conversationId, $date, $key, (int) $def['goal']);
        $after = ConversationPet::missionRow($conversationId, $date, $key);
        if ($after !== null && $after['completed_at'] !== null && ($before === null || $before['completed_at'] === null)) {
            ConversationPet::addGrowth($conversationId, (int) $def['points']);
        }
    }

    public static function update(int $conversationId, int $userId, ?string $name, ?bool $hidden, ?bool $attentionPush = null): array
    {
        self::assertDirectMember($conversationId, $userId);
        if ($name !== null) {
            $name = trim(mb_substr($name, 0, 40));
            ConversationPet::updateName($conversationId, $name !== '' ? $name : null);
        }
        if ($hidden !== null) {
            ConversationPet::setHidden($conversationId, $userId, $hidden);
        }
        if ($attentionPush !== null) {
            ConversationPet::setAttentionPush($conversationId, $userId, $attentionPush);
        }
        return self::present($conversationId, $userId) ?? [];
    }

    public static function destroy(int $conversationId, int $userId): void
    {
        self::assertDirectMember($conversationId, $userId);
        ConversationPet::deletePet($conversationId);
        Conversation::notice($conversationId, $userId, 'pet:removed');
    }

    private static function assertDirectMember(int $conversationId, int $userId): void
    {
        $conversation = Conversation::findFor($conversationId, $userId);
        if ($conversation === null) {
            throw new ActionError('Esta conversación ya no está disponible.', 404);
        }
        if (($conversation['type'] ?? '') !== 'direct') {
            throw new ActionError('Las mascotas solo están en chats directos.', 422);
        }
    }
}