<?php
declare(strict_types=1);

namespace Trevix\Models;

use Throwable;

/**
 * Configuración general editable desde el panel (tabla app_settings). Se lee una sola vez por petición;
 * si la base no responde (por ejemplo en la vista previa sin MySQL) se usan los valores por defecto.
 */
final class AppSetting extends Model
{
    public const DEFAULTS = [
        'site_name'                  => 'TREVIX',
        'registration_open'          => '1',
        'require_email_verification' => '0',
        'maintenance_mode'           => '0',
        'site_announcement'          => '',
        // IX (panel › Soporte IX). Vacío = el valor de config/app.php › ix.
        'ix_replies'                 => '1',
        'ix_welcome'                 => '1',
        'ix_model'                   => '',
        'ix_pause_hours'             => '',
        'ix_instructions'            => '',
        // MICHAEL AI (panel › MICHAEL AI). Vacío en modelo/pausa = config/app.php › michael_ai.
        'michael_enabled'            => '0',
        'michael_replies'            => '1',
        'michael_mode'               => 'auto',
        'michael_model'              => '',
        'michael_pause_hours'        => '',
        'michael_delay_seconds'      => '',
        'michael_memory'             => '1',
        'michael_humor'              => '1',
        'michael_emoji'              => '0',
        'michael_reply_length'       => 'short',
        'michael_personality'        => '',
        // Colaboradores y monedero (panel › Monedero). Importes en dólares (USD).
        'collab_min_followers'       => '500',
        'collab_min_avg_likes'       => '0',
        'collab_min_avg_views'       => '100',
        'collab_min_posts'           => '1',
        'collab_views_days'          => '7',
        'collab_commission'          => '20',
        'collab_apply_fee'           => '10',
        'verification_apply_fee'     => '24',
        'collab_min_price'           => '1',
        'collab_max_price'           => '500',
        'collab_max_days'            => '365',
        'wallet_max_topup'           => '1000',
        'wallet_min_withdrawal'      => '10',
        'wallet_infinite_admin'      => '1',
        // Regalos (panel › Regalos): porcentaje que se queda TREVIX de cada regalo enviado.
        'gift_commission'            => '30',
        // Regalos de Navidad (panel › Navidad): precios en USD, comisión, largo de la nota y opciones apagadas.
        'xmas_enabled'               => '1',
        'xmas_timezone'              => 'America/Bogota',
        'xmas_prices'                => '0.20,0.50,1.00,1.50,2.00,3.00,4.00,5.00',
        'xmas_commission'            => '10',
        'xmas_note_max'              => '200',
        'xmas_disabled_options'      => '',
        'xmas_blocked_words'         => '',
        // ODA-DS (panel › ODA-DS): precio por día en dólares y personas distintas por día en el feed.
        'ads_enabled'                => '1',
        'ads_daily_price'            => '1',
        'ads_reach_min'              => '100',
        'ads_reach_max'              => '300',
        'ads_max_days'               => '30',
        // Acceso anticipado Android (panel › Acceso Anticipado): enlace de testers e instrucciones del correo.
        'android_tester_url'         => '',
        'android_tester_instructions'=> '',
        // PayPal Checkout (panel › Monedero › Medios de pago). paypal_secret va cifrado.
        'paypal_client_id'           => '',
        'paypal_secret'              => '',
        'paypal_mode'                => 'live',
        // LiveKit (panel › LiveKit). livekit_api_secret va cifrado.
        'livekit_url'                => '',
        'livekit_api_key'            => '',
        'livekit_api_secret'         => '',
        'livekit_calls_audio'        => '1',
        'livekit_calls_video'        => '0',
        'livekit_live_broadcast'     => '1',
        'agora_app_id'               => '',
        'agora_app_certificate'      => '',
        'agora_customer_id'          => '',
        'agora_customer_secret'      => '',
        'agora_region'               => 'na',
        'obs_ingest_provider'        => 'livekit',
    ];

    /** Claves que el panel puede modificar. */
    public const EDITABLE = ['registration_open', 'require_email_verification', 'maintenance_mode', 'site_announcement',
        'ix_replies', 'ix_welcome', 'ix_model', 'ix_pause_hours', 'ix_instructions',
        'michael_enabled', 'michael_replies', 'michael_mode', 'michael_model', 'michael_pause_hours',
        'michael_delay_seconds', 'michael_memory', 'michael_humor', 'michael_emoji', 'michael_reply_length',
        'michael_personality',
        'collab_min_followers', 'collab_min_avg_likes', 'collab_min_avg_views', 'collab_min_posts', 'collab_views_days',
        'collab_commission', 'collab_apply_fee', 'collab_min_price', 'collab_max_price', 'collab_max_days',
        'verification_apply_fee', 'wallet_max_topup', 'wallet_min_withdrawal', 'wallet_infinite_admin',
        'gift_commission', 'xmas_enabled', 'xmas_timezone', 'xmas_prices', 'xmas_commission', 'xmas_note_max',
        'xmas_disabled_options', 'xmas_blocked_words', 'ads_enabled', 'ads_daily_price', 'ads_reach_min', 'ads_reach_max', 'ads_max_days',
        'android_tester_url', 'android_tester_instructions',
        'agora_app_id', 'agora_app_certificate', 'agora_customer_id', 'agora_customer_secret', 'agora_region', 'obs_ingest_provider',
        'livekit_url', 'livekit_api_key', 'livekit_api_secret', 'livekit_calls_audio', 'livekit_calls_video', 'livekit_live_broadcast'];

    /** Nombre corto y textos de cada valor (null = mostrar el valor tal cual), para mostrar cambios en la auditoría. */
    public const CHANGE_LABELS = [
        'registration_open'          => ['Registro', ['0' => 'cerrado', '1' => 'abierto']],
        'require_email_verification' => ['Correo verificado', ['0' => 'opcional', '1' => 'obligatorio']],
        'maintenance_mode'           => ['Mantenimiento', ['0' => 'desactivado', '1' => 'activado']],
        'site_announcement'          => ['Aviso general', []],
        'ix_replies'                 => ['Respuestas de IX', ['0' => 'en pausa', '1' => 'activas']],
        'ix_welcome'                 => ['Bienvenida de IX', ['0' => 'desactivada', '1' => 'activada']],
        'ix_model'                   => ['Modelo de IX', null],
        'ix_pause_hours'             => ['Horas de pausa de IX', null],
        'ix_instructions'            => ['Indicaciones para IX', []],
        'michael_enabled'            => ['MICHAEL AI', ['0' => 'desactivado', '1' => 'activado']],
        'michael_replies'            => ['MICHAEL AI: respuestas auto', ['0' => 'en pausa', '1' => 'activas']],
        'michael_mode'               => ['MICHAEL AI: modo', ['auto' => 'automático', 'manual' => 'manual']],
        'michael_model'              => ['MICHAEL AI: modelo', null],
        'michael_pause_hours'        => ['MICHAEL AI: horas de pausa', null],
        'michael_delay_seconds'      => ['MICHAEL AI: retraso (s)', null],
        'michael_memory'             => ['MICHAEL AI: memoria', ['0' => 'apagada', '1' => 'encendida']],
        'michael_humor'              => ['MICHAEL AI: humor', null],
        'michael_emoji'              => ['MICHAEL AI: emojis', null],
        'michael_reply_length'       => ['MICHAEL AI: longitud', ['short' => 'cortas', 'medium' => 'medianas']],
        'michael_personality'        => ['MICHAEL AI: personalidad', []],
        'collab_min_followers'       => ['Colaborador: seguidores mínimos', null],
        'collab_min_avg_likes'       => ['Colaborador: promedio de «Me gusta»', null],
        'collab_min_avg_views'       => ['Colaborador: promedio de visualizaciones', null],
        'collab_min_posts'           => ['Colaborador: publicaciones mínimas', null],
        'collab_views_days'          => ['Colaborador: días para las visualizaciones', null],
        'collab_commission'          => ['Comisión de TREVIX (%)', null],
        'collab_apply_fee'           => ['Tarifa única de solicitud de colaborador (USD)', null],
        'verification_apply_fee'     => ['Tarifa anual de verificado sin requisitos (USD)', null],
        'collab_min_price'           => ['Precio mínimo de suscripción (USD)', null],
        'collab_max_price'           => ['Precio máximo de suscripción (USD)', null],
        'collab_max_days'            => ['Días máximos por suscripción', null],
        'wallet_max_topup'           => ['Recarga máxima (USD)', null],
        'wallet_min_withdrawal'      => ['Retiro mínimo (USD)', null],
        'wallet_infinite_admin'      => ['Monedero infinito (admin)', ['0' => 'desactivado', '1' => 'activado']],
        'gift_commission'            => ['Comisión de TREVIX en regalos (%)', null],
        'xmas_enabled'               => ['Regalos de Navidad', ['0' => 'desactivados', '1' => 'activos']],
        'xmas_timezone'              => ['Navidad: zona horaria', null],
        'xmas_prices'                => ['Navidad: precios (USD)', null],
        'xmas_commission'            => ['Navidad: comisión de TREVIX (%)', null],
        'xmas_note_max'              => ['Navidad: caracteres de la nota', null],
        'xmas_disabled_options'      => ['Navidad: personalizaciones apagadas', null],
        'xmas_blocked_words'         => ['Navidad: palabras bloqueadas', []],
        'ads_enabled'                => ['ODA-DS', ['0' => 'pausado', '1' => 'activo']],
        'ads_daily_price'            => ['ODA-DS: precio por día (USD)', null],
        'ads_reach_min'              => ['ODA-DS: personas mínimas por día', null],
        'ads_reach_max'              => ['ODA-DS: personas máximas por día', null],
        'ads_max_days'               => ['ODA-DS: días máximos por campaña', null],
        'android_tester_url'         => ['Acceso anticipado: URL de testers', null],
        'android_tester_instructions'=> ['Acceso anticipado: instrucciones', []],
    ];

    /** Describe un cambio de configuración, p. ej. "Registro: abierto → cerrado". */
    public static function describeChange(string $key, array $change): string
    {
        [$label, $values] = self::CHANGE_LABELS[$key] ?? [$key, []];
        $label = t($label);
        if ($values === null) {
            return $label . ': ' . ((string) ($change[0] ?? '') ?: t('predeterminado')) . ' → ' . ((string) ($change[1] ?? '') ?: t('predeterminado'));
        }
        if ($values === []) {
            $new = (string) ($change[1] ?? '');
            return $label . ': ' . ($new === '' ? t('quitado') : t('actualizado'));
        }
        return $label . ': ' . t($values[(string) ($change[0] ?? '')] ?? '?') . ' → ' . t($values[(string) ($change[1] ?? '')] ?? '?');
    }

    private static ?array $cache = null;

    /** @return array<string, string> */
    public static function all(): array
    {
        if (self::$cache !== null) {
            return self::$cache;
        }
        $values = self::DEFAULTS;
        try {
            foreach (self::fetchAll('SELECT setting_key, setting_value FROM app_settings') as $row) {
                if (array_key_exists($row['setting_key'], $values)) {
                    $values[$row['setting_key']] = (string) ($row['setting_value'] ?? '');
                }
            }
        } catch (Throwable) {
            // Sin base de datos se mantienen los valores por defecto.
        }
        return self::$cache = $values;
    }

    public static function get(string $key): string
    {
        return self::all()[$key] ?? '';
    }

    public static function flag(string $key): bool
    {
        return self::get($key) === '1';
    }

    /**
     * Guarda los valores que cambiaron y devuelve [clave => [antes, después]].
     * @param array<string, string> $values
     */
    public static function save(array $values): array
    {
        $current = self::all();
        $changes = [];
        foreach (self::EDITABLE as $key) {
            if (!array_key_exists($key, $values) || $values[$key] === $current[$key]) {
                continue;
            }
            self::execute(
                'INSERT INTO app_settings (setting_key, setting_value) VALUES (?, ?)
                 ON DUPLICATE KEY UPDATE setting_value = ?',
                [$key, $values[$key], $values[$key]]
            );
            $changes[$key] = [$current[$key], $values[$key]];
        }
        self::$cache = null;
        return $changes;
    }

    public static function set(string $key, string $value): void
    {
        if (!array_key_exists($key, self::DEFAULTS)) {
            throw new \InvalidArgumentException('Clave de configuración no reconocida: ' . $key);
        }
        self::execute(
            'INSERT INTO app_settings (setting_key, setting_value) VALUES (?, ?)
             ON DUPLICATE KEY UPDATE setting_value = ?',
            [$key, $value, $value]
        );
        self::$cache = null;
    }
}
