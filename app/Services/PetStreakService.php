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

    /** Zona por defecto (producto CO): medianoche del iniciador de la mascota. */
    public const DEFAULT_TIMEZONE = 'America/Bogota';

    private const MISSIONS = [
        'messages_5'   => ['goal' => 5, 'points' => 4, 'label' => 'Envíen 5 mensajes en el chat'],
        'daily_pair'   => ['goal' => 1, 'points' => 1, 'label' => 'Envíense al menos un mensaje entre ustedes'],
        'media_1'      => ['goal' => 1, 'points' => 4, 'label' => 'Envíense fotos o videos entre ustedes'],
        'shared_posts' => ['goal' => 2, 'points' => 2, 'label' => 'Compartan 2 publicaciones en el chat'],
    ];

    /**
     * ISO 3166-1 alfa-2 → IANA. Si el país no está, se usa DEFAULT_TIMEZONE.
     * @var array<string, string>
     */
    private const COUNTRY_TZ = [
        'CO' => 'America/Bogota',
        'MX' => 'America/Mexico_City',
        'AR' => 'America/Argentina/Buenos_Aires',
        'CL' => 'America/Santiago',
        'PE' => 'America/Lima',
        'EC' => 'America/Guayaquil',
        'VE' => 'America/Caracas',
        'BO' => 'America/La_Paz',
        'PY' => 'America/Asuncion',
        'UY' => 'America/Montevideo',
        'PA' => 'America/Panama',
        'CR' => 'America/Costa_Rica',
        'GT' => 'America/Guatemala',
        'HN' => 'America/Tegucigalpa',
        'SV' => 'America/El_Salvador',
        'NI' => 'America/Managua',
        'DO' => 'America/Santo_Domingo',
        'CU' => 'America/Havana',
        'PR' => 'America/Puerto_Rico',
        'US' => 'America/New_York',
        'CA' => 'America/Toronto',
        'BR' => 'America/Sao_Paulo',
        'ES' => 'Europe/Madrid',
        'PT' => 'Europe/Lisbon',
        'FR' => 'Europe/Paris',
        'IT' => 'Europe/Rome',
        'DE' => 'Europe/Berlin',
        'GB' => 'Europe/London',
        'IE' => 'Europe/Dublin',
        'NL' => 'Europe/Amsterdam',
        'BE' => 'Europe/Brussels',
        'CH' => 'Europe/Zurich',
        'AT' => 'Europe/Vienna',
        'PL' => 'Europe/Warsaw',
        'SE' => 'Europe/Stockholm',
        'NO' => 'Europe/Oslo',
        'DK' => 'Europe/Copenhagen',
        'FI' => 'Europe/Helsinki',
        'RU' => 'Europe/Moscow',
        'TR' => 'Europe/Istanbul',
        'IL' => 'Asia/Jerusalem',
        'AE' => 'Asia/Dubai',
        'SA' => 'Asia/Riyadh',
        'IN' => 'Asia/Kolkata',
        'PK' => 'Asia/Karachi',
        'BD' => 'Asia/Dhaka',
        'TH' => 'Asia/Bangkok',
        'VN' => 'Asia/Ho_Chi_Minh',
        'PH' => 'Asia/Manila',
        'ID' => 'Asia/Jakarta',
        'MY' => 'Asia/Kuala_Lumpur',
        'SG' => 'Asia/Singapore',
        'JP' => 'Asia/Tokyo',
        'KR' => 'Asia/Seoul',
        'CN' => 'Asia/Shanghai',
        'TW' => 'Asia/Taipei',
        'HK' => 'Asia/Hong_Kong',
        'AU' => 'Australia/Sydney',
        'NZ' => 'Pacific/Auckland',
        'ZA' => 'Africa/Johannesburg',
        'EG' => 'Africa/Cairo',
        'NG' => 'Africa/Lagos',
        'KE' => 'Africa/Nairobi',
        'MA' => 'Africa/Casablanca',
    ];

    /** @deprecated Usar todayForConversation / todayForCountry. UTC solo como fallback. */
    public static function today(): string
    {
        return self::todayForCountry(null);
    }

    public static function timezoneForCountry(?string $country): string
    {
        $code = strtoupper(trim((string) $country));
        if ($code !== '' && isset(self::COUNTRY_TZ[$code])) {
            return self::COUNTRY_TZ[$code];
        }
        return self::DEFAULT_TIMEZONE;
    }

    public static function todayForCountry(?string $country): string
    {
        try {
            $tz = new \DateTimeZone(self::timezoneForCountry($country));
            return (new \DateTimeImmutable('now', $tz))->format('Y-m-d');
        } catch (\Throwable) {
            return (new \DateTimeImmutable('now', new \DateTimeZone(self::DEFAULT_TIMEZONE)))->format('Y-m-d');
        }
    }

    public static function dayBefore(string $ymd): string
    {
        return (new \DateTimeImmutable($ymd . ' 12:00:00'))->modify('-1 day')->format('Y-m-d');
    }

    public static function todayForConversation(int $conversationId): string
    {
        return self::todayForCountry(ConversationPet::inviterCountry($conversationId));
    }

    /**
     * Días visibles + si la racha está encendida hoy (ambos escribieron en el día local del iniciador).
     * Tras la medianoche local se apaga hasta que vuelvan a escribirse; si se saltan un día, days=0.
     *
     * @return array{days:int, on:bool, today:string}
     */
    public static function streakDisplay(?string $country, int $streakDays, ?string $lastStreakOn): array
    {
        $today = self::todayForCountry($country);
        $yesterday = self::dayBefore($today);
        $last = $lastStreakOn !== null && $lastStreakOn !== '' ? substr($lastStreakOn, 0, 10) : null;
        if ($last === null) {
            return ['days' => 0, 'on' => false, 'today' => $today];
        }
        // Se saltaron un día completo → racha rota.
        if ($last < $yesterday) {
            return ['days' => 0, 'on' => false, 'today' => $today];
        }
        $days = max(0, $streakDays);
        // Encendida solo si ambos ya escribieron hoy (last_streak_on = hoy local).
        // Tras la medianoche del país del iniciador queda apagada (on=false) hasta que se escriban de nuevo;
        // los días se siguen exponiendo si aún están a tiempo (ayer) para no perder el conteo visual.
        $on = $last === $today;
        if ($last === $yesterday && !$on) {
            return ['days' => $days, 'on' => false, 'today' => $today];
        }
        return ['days' => $days, 'on' => $on, 'today' => $today];
    }

    /** Pone streak_days=0 si last_streak_on es anterior a ayer (día local del iniciador). */
    public static function expireIfBroken(int $conversationId): void
    {
        $pet = ConversationPet::row($conversationId);
        if ($pet === null || ($pet['status'] ?? '') !== 'active') {
            return;
        }
        $today = self::todayForConversation($conversationId);
        $yesterday = self::dayBefore($today);
        $last = $pet['last_streak_on'] ?? null;
        if ($last !== null && $last !== '' && substr((string) $last, 0, 10) < $yesterday && (int) $pet['streak_days'] > 0) {
            ConversationPet::clearStreakDays($conversationId);
        }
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
        self::expireIfBroken($conversationId);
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
        $country = ConversationPet::inviterCountry($conversationId);
        $today = self::todayForCountry($country);
        $display = self::streakDisplay($country, (int) $pet['streak_days'], $pet['last_streak_on'] ?? null);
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
        // Días reales en DB (tras expire); la app oculta ×N hasta eclosionar (stage baby / ≥3).
        $rawDays = (int) $pet['streak_days'];
        return [
            'status'            => (string) $pet['status'],
            'stage'             => (string) $pet['stage'],
            'streak_days'       => $rawDays,
            'streak_on'         => $display['on'],
            'streak_visible_days' => $display['days'],
            'last_streak_on'    => $pet['last_streak_on'] ?? null,
            'streak_today'      => $today,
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
        self::expireIfBroken($conversationId);
        $today = self::todayForConversation($conversationId);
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