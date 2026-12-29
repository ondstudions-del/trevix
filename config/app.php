<?php
declare(strict_types=1);

/*
 * Configuración general de TREVIX.
 * Los valores sensibles o propios de cada servidor se sobrescriben en config/local.php
 * (ver config/local.example.php). Nunca subas config/local.php al repositorio.
 */

$env = getenv('TREVIX_ENV') ?: 'development';

return [
    'name'     => 'TREVIX',
    'tagline'  => 'Conecta. Comparte. Descubre.',
    'env'      => $env,
    'debug'    => $env !== 'production',
    'url'      => getenv('TREVIX_URL') ?: '',
    'timezone' => 'America/Bogota',
    'locale'   => 'es',

    // Responsable de TREVIX en los Términos y la Política de privacidad (legal.php). updated: fecha de la versión vigente.
    'legal' => [
        'owner'   => 'OOODAAA',
        'founder' => 'Carlos Eduardo Solorzano Torres',
        'country' => 'Colombia',
        'email'   => 'soporte.trevix@ond-s.com',
        'updated' => '11 de noviembre de 2026',
    ],

    // Portal corporativo ond-s.com (novedades @onds, visitas, SEO). Sobrescribe canonical en local.php si hace falta.
    'onds_site' => [
        'brand_username' => 'onds',
        'canonical_host' => getenv('ONDS_CANONICAL_URL') ?: 'https://ond-s.com',
        'trevix_app_url' => getenv('TREVIX_URL') ?: 'https://treviix.app',
        'early_access_path' => 'early-access.php',
        'assets_base'    => getenv('ONDS_ASSETS_URL') ?: 'https://treviix.app',
        'posts_per_page' => 12,
        'byperon_label'  => 'ByPeron',
        'byperon_search' => 'ByPeron',
        'byperon_intro'  => [
            'ByPeron 4.0 es la línea de evolución de producto OOODAAA: experiencias conectadas, IA útil y plataformas que priorizan a las personas.',
            'Cada versión mayor documenta betas, cambios de arquitectura y lanzamientos que luego llegan a TREVIX y a futuros productos del ecosistema.',
            'Aquí encontrarás comunicados oficiales de @onds y el historial de versiones posteriores a la 4.0.',
        ],
    ],

    // Fase 1: las vistas de la aplicación se pueden recorrer con contenido de demostración.
    // Se ignora automáticamente cuando env = production.
    'preview_mode' => true,

    'session' => [
        'name'             => 'trevix_session',
        // 0 = no cerrar la sesión web por inactividad (sigue regenerándose el id por seguridad).
        'idle_timeout'     => 0,
        // Cookie persistente 30 días: la web no te saca al cerrar el navegador tras un rato.
        'cookie_lifetime'  => 60 * 60 * 24 * 30,
        'regenerate_after' => 60 * 15,
    ],

    'security' => [
        'password_min_length' => 10,
        'rate_limits' => [
            // Intentos fallidos por IP + cuenta y, en general, por IP.
            'login'            => ['max' => 5, 'window' => 15 * 60],
            'login_ip'         => ['max' => 20, 'window' => 15 * 60],
            // VINCRIPTAR: start por IP del dispositivo nuevo; scan/manual por usuario autenticado.
            'device_link_start' => ['max' => 12, 'window' => 15 * 60],
            'device_link_scan'  => ['max' => 30, 'window' => 15 * 60],
            // Cuentas creadas por IP e intentos de registro por IP.
            'register'         => ['max' => 3, 'window' => 60 * 60],
            'register_attempt' => ['max' => 15, 'window' => 15 * 60],
            // Solicitudes de acceso anticipado Android por IP (éxitos e intentos).
            'early_access'     => ['max' => 3, 'window' => 60 * 60],
            'early_access_ip'  => ['max' => 20, 'window' => 60 * 60],
            // Solicitudes de recuperación por IP + correo y por IP.
            'password_reset'    => ['max' => 3, 'window' => 60 * 60],
            'password_reset_ip' => ['max' => 10, 'window' => 60 * 60],
            // Contraseña actual incorrecta en acciones sensibles (por usuario).
            'password_confirm'  => ['max' => 5, 'window' => 15 * 60],
            // Correos de verificación y de cambio de correo enviados por usuario.
            'verify_email'      => ['max' => 3, 'window' => 60 * 60],
            'email_change'      => ['max' => 3, 'window' => 60 * 60],
            // Contenido creado por usuario.
            'post_create'       => ['max' => 10, 'window' => 10 * 60],
            'comment_create'    => ['max' => 30, 'window' => 10 * 60],
            'interaction'       => ['max' => 300, 'window' => 10 * 60],
            // Seguir, dejar de seguir, responder solicitudes y bloquear (por usuario).
            'follow'            => ['max' => 60, 'window' => 10 * 60],
            'block'             => ['max' => 20, 'window' => 10 * 60],
            'message_send'      => ['max' => 40, 'window' => 5 * 60],
            // Reaccionar, fijar, eliminar para ti, reenviar y cambiar ajustes del chat.
            'message_action'    => ['max' => 120, 'window' => 5 * 60],
            // Grupos creados por usuario y acciones en grupos (entrar, invitar, quitar, ajustes) por usuario.
            'group_create'      => ['max' => 10, 'window' => 24 * 60 * 60],
            'group_action'      => ['max' => 60, 'window' => 10 * 60],
            // Intentos de recuperar la clave del cifrado con el PIN (por usuario) y cambios de clave.
            'e2ee_pin'          => ['max' => 5, 'window' => 15 * 60],
            'e2ee_keys'         => ['max' => 30, 'window' => 60 * 60],
            // PIN de los chats privados incorrecto (buscador o diálogo), cambios (crear, cambiar, olvidé, desactivar)
            // y exportaciones, por usuario.
            'private_pin'       => ['max' => 10, 'window' => 15 * 60],
            'private_chats'     => ['max' => 20, 'window' => 60 * 60],
            'private_export'    => ['max' => 10, 'window' => 60 * 60],
            // Limpiezas del almacenamiento del chat (por usuario).
            'chat_storage'      => ['max' => 10, 'window' => 60 * 60],
            'story_create'      => ['max' => 20, 'window' => 60 * 60],
            // Publicar o borrar la nota y cambiar la lista de mejores amigos (por usuario).
            'note_create'       => ['max' => 20, 'window' => 60 * 60],
            // Dar o quitar me gusta a una nota (por usuario).
            'note_like'         => ['max' => 120, 'window' => 10 * 60],
            'close_friends'     => ['max' => 200, 'window' => 10 * 60],
            'community_create'  => ['max' => 3, 'window' => 24 * 60 * 60],
            // Unirse, salir, responder solicitudes y moderar miembros (por usuario).
            'community_action'  => ['max' => 60, 'window' => 10 * 60],
            'report'            => ['max' => 20, 'window' => 60 * 60],
            // Solicitudes de verificado enviadas por usuario.
            'verification_request' => ['max' => 3, 'window' => 24 * 60 * 60],
            // Solicitudes de verificado de comunidad o grupo (por administrador principal).
            'entity_verification' => ['max' => 5, 'window' => 24 * 60 * 60],
            // Canciones enviadas a revisión por artista.
            'song_submit'       => ['max' => 10, 'window' => 24 * 60 * 60],
            // Búsquedas en catálogos externos (Audius, Free To Use, GIPHY) y canciones tomadas de ellos (por usuario).
            'catalog_search'    => ['max' => 120, 'window' => 10 * 60],
            'song_import'       => ['max' => 60, 'window' => 60 * 60],
            // Sugerencias de @menciones mientras se escribe (por usuario).
            'mention_search'    => ['max' => 300, 'window' => 10 * 60],
            // Acciones del panel de administración (por moderador o administrador).
            'admin_action'      => ['max' => 120, 'window' => 10 * 60],
            // Respuestas de IX por persona y en total al día (cuota de la API de Gemini); avisos de IX sin responder.
            'ix_reply'          => ['max' => 30, 'window' => 60 * 60],
            'ix_daily'          => ['max' => 1500, 'window' => 24 * 60 * 60],
            'ix_notice'         => ['max' => 1, 'window' => 60 * 60],
            // Cuenta conversacional automatizada (panel MICHAEL AI).
            'michael_reply'     => ['max' => 40, 'window' => 60 * 60],
            'michael_daily'     => ['max' => 2000, 'window' => 24 * 60 * 60],
            // Apelaciones enviadas por cuenta.
            'appeal'            => ['max' => 3, 'window' => 24 * 60 * 60],
            // Traducciones de publicaciones con IA por persona (las ya traducidas se sirven de la copia guardada).
            'translate'         => ['max' => 60, 'window' => 60 * 60],
            'translate_daily'   => ['max' => 2000, 'window' => 24 * 60 * 60],
            // Traducción automática de chats: llamadas a la IA (cada una traduce un lote de mensajes).
            'chat_translate'       => ['max' => 300, 'window' => 60 * 60],
            'chat_translate_daily' => ['max' => 6000, 'window' => 24 * 60 * 60],
            // Vistas previas de enlaces (publicaciones y chats); las repetidas salen de la caché igual.
            'link_preview'         => ['max' => 400, 'window' => 60 * 60],
            // Publicaciones revisadas por la IA (temas y +18) en total por minuto y por día, y predicciones de gustos
            // del feed en total al día (cada persona como mucho una al día).
            'content_ai'        => ['max' => 15, 'window' => 60],
            'content_ai_daily'  => ['max' => 2000, 'window' => 24 * 60 * 60],
            'taste_daily'       => ['max' => 1000, 'window' => 24 * 60 * 60],
            // Recargas y retiros pedidos por persona; compras de suscripciones y cambios del plan de colaborador.
            'wallet_request'    => ['max' => 10, 'window' => 24 * 60 * 60],
            // Compras de Google Play enviadas a comprobar por persona (la app las reenvía si no recibe respuesta).
            'wallet_play'       => ['max' => 40, 'window' => 60 * 60],
            'subscribe'         => ['max' => 20, 'window' => 60 * 60],
            'collab_plan'       => ['max' => 20, 'window' => 60 * 60],
            // Regalos: compras para guardar y envíos por persona; cambios de la campana del perfil.
            'gift_buy'          => ['max' => 30, 'window' => 60 * 60],
            'gift_send'         => ['max' => 60, 'window' => 60 * 60],
            // Regalos de Navidad: envíos (cada uno puede llevar varios regalos), árboles creados y aperturas.
            'xmas_send'         => ['max' => 40, 'window' => 60 * 60],
            'xmas_tree'         => ['max' => 6, 'window' => 60 * 60],
            'xmas_open'         => ['max' => 300, 'window' => 60 * 60],
            'pet_emote_send'    => ['max' => 40, 'window' => 5 * 60],
            'pet_attention_push'=> ['max' => 4, 'window' => 6 * 3600],
            'profile_alert'     => ['max' => 60, 'window' => 60 * 60],
            // ODA-DS: campañas creadas por persona.
            'ad_create'         => ['max' => 10, 'window' => 60 * 60],
            // Cambios de nombre o portada de un sonido original propio; listas de reproducción (crear, editar,
            // agregar o quitar videos); señales de tiempo visto y de compartir para «Para ti» (por persona).
            'sound_edit'        => ['max' => 30, 'window' => 60 * 60],
            'playlist_action'   => ['max' => 120, 'window' => 10 * 60],
            'post_signal'       => ['max' => 900, 'window' => 10 * 60],
            // Registro del token de Firebase del teléfono (la app lo renueva al abrir) y envíos del panel por admin.
            'push_register'     => ['max' => 30, 'window' => 60 * 60],
            'push_campaign'     => ['max' => 10, 'window' => 60 * 60],
        ],
        // Vigencia de los enlaces enviados por correo, en segundos.
        'token_ttl' => [
            'email_verification' => 60 * 60 * 48,
            'password_reset'     => 60 * 60,
            'email_change'       => 60 * 60 * 24,
        ],
        'reserved_usernames' => [
            'admin', 'administrador', 'administrator', 'superadmin', 'root', 'system', 'sistema', 'trevix',
            'soporte', 'support', 'ayuda', 'help', 'moderador', 'moderator', 'staff', 'oficial', 'official',
            'seguridad', 'security', 'api', 'www', 'mail', 'login', 'register', 'settings', 'null', 'undefined',
        ],
    ],

    /*
     * Envío de correos.
     *  - log:  escribe los correos en storage/logs/mail.log (solo desarrollo).
     *  - mail: función mail() de PHP del servidor.
     *  - smtp: servidor SMTP con autenticación (ssl en el puerto 465 o tls con STARTTLS en el 587).
     */
    'mail' => [
        'driver'       => getenv('TREVIX_MAIL_DRIVER') ?: 'log',
        'from_address' => getenv('TREVIX_MAIL_FROM') ?: 'no-reply@localhost',
        'from_name'    => 'TREVIX',
        'smtp' => [
            'host'       => getenv('TREVIX_SMTP_HOST') ?: '',
            'port'       => (int) (getenv('TREVIX_SMTP_PORT') ?: 465),
            'encryption' => getenv('TREVIX_SMTP_ENCRYPTION') ?: 'ssl',
            'username'   => getenv('TREVIX_SMTP_USER') ?: '',
            'password'   => getenv('TREVIX_SMTP_PASS') ?: '',
            'timeout'    => 15,
        ],
    ],

    'uploads' => [
        'max_files_per_post' => 10,
        // Imágenes de publicaciones: se reescalan hasta este lado mayor (los GIF se conservan para mantener la animación).
        'post_image_max_side' => 2048,
        'message_image_max_side' => 1600,
        'comment_image_max_side' => 1200,
        // Historias: imágenes hasta 1920 px de lado mayor y videos más livianos que los de publicaciones.
        'story_image_max_side' => 1920,
        'story_video_max_bytes' => 30 * 1024 * 1024,
        // Duración máxima de un video de historia (se comprueba en el navegador y se respeta al reproducir).
        'story_video_seconds' => 30,
        // Fotos de perfil y portadas: se reprocesan en el servidor con GD.
        'profile' => [
            'max_bytes'  => 5 * 1024 * 1024,
            'max_pixels' => 25_000_000,
            'avatar'     => ['width' => 400, 'height' => 400],
            'cover'      => ['width' => 1500, 'height' => 500],
            'song_cover' => ['width' => 600, 'height' => 600],
            'event_cover' => ['width' => 1200, 'height' => 630],
        ],
        // Canciones de artistas: MP3 o M4A (AAC), validadas por su contenido real.
        'audio' => [
            'max_bytes'   => 20 * 1024 * 1024,
            'min_seconds' => 15,
            'max_seconds' => 15 * 60,
            'mimes'       => ['audio/mpeg', 'audio/mp4', 'audio/x-m4a', 'audio/aac'],
            'extensions'  => ['mp3', 'm4a'],
        ],
        'image' => [
            'max_bytes'  => 8 * 1024 * 1024,
            'max_pixels' => 25_000_000,
            'mimes'      => ['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif'],
            'extensions' => ['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'heif'],
        ],
        // Videos de publicaciones (todos aparecen también en Reels): hasta 5 minutos, leídos del propio archivo.
        'video' => [
            'max_bytes'  => 300 * 1024 * 1024,
            'max_seconds' => 300,
            'mimes'      => ['video/mp4', 'video/webm', 'video/quicktime'],
            'extensions' => ['mp4', 'webm', 'mov'],
        ],
        // Notas de voz de los chats: WAV PCM (navegador), M4A/AAC (app) o MP3; formato y duración se leen del archivo.
        'voice' => [
            'max_bytes'   => 10 * 1024 * 1024,
            'min_seconds' => 1,
            'max_seconds' => 300,
        ],
    ],

    /*
     * Servicios externos. Las claves van solo en config/local.php del servidor (nunca en el repositorio).
     *  - audius / freetouse: catálogos de música libres; no requieren clave.
     *  - giphy: GIF y stickers en comentarios y mensajes; sin clave la función se muestra como no disponible.
     */
    'services' => [
        'audius'    => ['app_name' => 'TREVIX'],
        'freetouse' => [],
        'giphy'     => ['api_key' => getenv('TREVIX_GIPHY_KEY') ?: '', 'rating' => 'pg-13', 'lang' => 'es'],
        // Segundos que se guardan en storage/cache las respuestas de búsqueda de los catálogos.
        'cache_ttl' => 600,
        'timeout'   => 8,
    ],

    /*
     * Google Play Billing: recargas del monedero compradas en la app de Android. service_account es la ruta (absoluta
     * o relativa a la raíz) del JSON de la cuenta de servicio de Google Cloud con acceso a la Google Play Developer
     * API; va solo en el servidor (por ejemplo storage/private/, que no se sirve por HTTP ni entra en git). Sin ese
     * archivo, la app no ofrece la compra con Google Play.
     */
    'google_play' => [
        'package'         => 'com.ondsc.trevix',
        'service_account' => getenv('TREVIX_GOOGLE_PLAY_SA') ?: '',
    ],

    // PayPal Checkout: client_id (público en la app) y secret solo en el servidor (config/local.php).
    'paypal' => [
        'client_id' => getenv('TREVIX_PAYPAL_CLIENT_ID') ?: '',
        'secret'    => getenv('TREVIX_PAYPAL_SECRET') ?: '',
        'mode'      => getenv('TREVIX_PAYPAL_MODE') ?: 'sandbox', // sandbox | live
    ],

    // LiveKit: llamadas y live (wss://…). También panel admin o config/livekit.credentials.php.
    'livekit' => [
        'url'        => getenv('TREVIX_LIVEKIT_URL') ?: '',
        'api_key'    => getenv('TREVIX_LIVEKIT_API_KEY') ?: '',
        'api_secret' => getenv('TREVIX_LIVEKIT_API_SECRET') ?: '',
    ],

    /*
     * Avisos con la app cerrada por Firebase Cloud Messaging (plan gratuito). service_account: ruta del JSON de la
     * cuenta de servicio del proyecto de Firebase (solo en el servidor, p. ej. storage/private/firebase.json). Los
     * identificadores de las apps (app_id y api_key de google-services.json y GoogleService-Info.plist) no son
     * secretos, pero se configuran en config/local.php junto con lo demás. Sin cuenta de servicio, TREVIX sigue con sus
     * avisos sin Firebase (servicio de Android y revisión periódica en iPhone).
     */
    'push' => [
        'fcm' => [
            'service_account' => getenv('TREVIX_FCM_SA') ?: '',
            'project_id'      => '',
            'sender_id'       => '',
            'android'         => ['app_id' => '', 'api_key' => ''],
            'ios'             => ['app_id' => '', 'api_key' => ''],
        ],
        // Envíos simultáneos a Firebase y teléfonos por tanda en los envíos del panel.
        'concurrency' => 40,
        'batch'       => 500,
    ],

    /*
     * IX: asistente de soporte con la API de Gemini (Google AI Studio). Responde los mensajes privados que recibe la
     * cuenta @username, clasifica las peticiones, quejas, reclamos, errores, sugerencias y reportes (admin/support.php)
     * y da la bienvenida por mensaje a cada cuenta nueva. La clave va solo en config/local.php del servidor; sin ella,
     * la bienvenida usa textos propios y los mensajes quedan registrados para el equipo.
     * human_pause_hours: si alguien del equipo escribe desde @username, IX calla en ese chat durante esas horas.
     */
    'ix' => [
        'name'              => 'IX',
        'username'          => 'soport',
        'api_key'           => getenv('TREVIX_GEMINI_KEY') ?: '',
        'model'             => 'gemini-3.5-flash-lite',
        'timeout'           => 20,
        'history'           => 20,
        'human_pause_hours' => 12,
        'welcome'           => true,
    ],

    /*
     * Cuenta conversacional automatizada (panel admin › MICHAEL AI). Reutiliza la clave Gemini de IX.
     * El username solo identifica la cuenta existente; no documentarlo en textos públicos.
     */
    'michael_ai' => [
        'username'          => 'michael',
        'model'             => 'gemini-2.5-flash',
        'history'           => 40,
        'human_pause_hours' => 12,
        'delay_seconds'     => 3,
        'persona_blurb'     => 'Tienes 17 años. Cumpleaños: 12 de febrero. Naciste/procedes de Yopal, Casanare, Colombia, y vives en Puerto Jordán, Arauca, Colombia. Usas TREVIX como cualquier otra persona.',
    ],

    'limits' => [
        'post_body'    => 2000,
        'comment_body' => 1000,
        'bio'          => 300,
        'display_name' => 60,
        'hashtags_per_post' => 10,
        'feed_page'         => 15,
        'featured_on_feed'  => 3,     // destacadas arriba de «Para ti»
        'comments_page'     => 30,
        'people_page'       => 30,
        'message_body'      => 2000,
        'messages_page'     => 40,
        'notifications_page' => 30,
        'mentions_per_text' => 10,
        'story_text'        => 300,
        'story_caption'     => 200,
        'community_name'    => 80,
        'community_description' => 500,
        'communities_page'  => 24,
        'members_page'      => 30,
        'report_details'    => 1000,
        'moderation_note'   => 255,
        'site_announcement' => 200,
        'admin_page'        => 25,
        // Unidades de un regalo por compra; personas avisadas por la campana del perfil en cada publicación.
        'gift_buy_max'      => 20,
        // Regalos de Navidad por envío.
        'xmas_batch_max'    => 20,
        'profile_alerts_fanout' => 2000,
        'song_title'        => 100,
        'song_featuring'    => 120,
        'songs_page'        => 24,
        // Fragmento de una canción en publicaciones e historias, y duración de una foto o texto con música.
        'song_clip_seconds' => 30,
        'story_song_seconds' => 15,
        // Días máximos de una suspensión impuesta por un moderador (los administradores pueden suspender sin fecha).
        'moderator_suspension_days' => 30,
    ],
    /*
     * Requisitos para pedir el verificado: seguidores, promedio de «Me gusta», invitaciones con enlace de registro,
     * y sin advertencias en warning_days. Si no los cumple (pero sí está sin advertencias), puede pagar
     * verification_apply_fee (app_settings) por paid_months. Tras un rechazo: reapply_days.
     */
    'verification' => [
        'min_followers' => 500,
        'min_avg_likes' => 100,
        'min_posts'     => 5,
        'recent_posts'  => 10,
        'min_invites'   => 30,
        'warning_days'  => 30,
        'reapply_days'  => 30,
        'paid_months'   => 12,
    ],
    /*
     * Chat de la app. disappear_options: duraciones de los mensajes temporales en segundos (0 = desactivados).
     * wallpapers: fondos predefinidos (la app los dibuja; aquí solo se validan las claves). reactions: las de
     * acceso rápido (se acepta cualquier emoji).
     */
    'chat' => [
        'disappear_options' => [0 => 'Desactivados', 86400 => '24 horas', 604800 => '7 días', 7776000 => '90 días'],
        'max_pins'          => 3,
        // Chats fijados arriba en la bandeja de cada persona.
        'max_pinned_chats'  => 3,
        'max_forward'       => 5,
        'nickname_max'      => 40,
        'location_name_max' => 120,
        'search_results'    => 50,
        'wallpapers'        => [
            'default'       => 'Predeterminado',
            'sunset'        => 'Atardecer',
            'midnight'      => 'Medianoche',
            'lavender'      => 'Lavanda',
            'hearts'        => 'Corazones',
            'stars'         => 'Estrellas',
            'bubbles'       => 'Burbujas',
            'pride'         => 'Orgullo',
            'synthwave'     => 'Costa neón',
            'stadium'       => 'Estadio',
            'pride_sky'     => 'Orgullo al cielo',
            'violet_hearts' => 'Corazones violeta',
            'rooftop'       => 'Azotea',
            'mesh_iris'     => 'Iris',
            'waves_tide'    => 'Marea',
            'silk_rose'     => 'Seda rosa',
            'silk_onyx'     => 'Seda ónix',
            'glass_prism'   => 'Prisma',
            'topo_sage'     => 'Salvia',
            'topo_night'    => 'Mapa nocturno',
            'halo_solar'    => 'Halo solar',
            'halo_lunar'    => 'Halo lunar',
            'grain_dune'    => 'Duna suave',
            'nebula'        => 'Nebulosa',
            'mint_mist'     => 'Bruma menta',
            'depth_cosmos'  => 'Cosmos 3D',
            'depth_peaks'   => 'Montañas 3D',
            'depth_orbs'    => 'Orbes 3D',
            'depth_city'    => 'Ciudad 3D',
        ],
        // Reacciones rápidas predeterminadas (la primera es la del doble toque); cada persona puede cambiarlas.
        'reactions'         => ['❤️', '😂', '😮', '😢', '😡', '👍'],
        'max_quick_reactions' => 6,
        // Estilo del chat (color de las burbujas propias): lo eligen los dos en un chat o el administrador del grupo.
        'themes'            => [
            'trevix'        => 'TREVIX',
            'sunset'        => 'Atardecer',
            'berry'         => 'Frutos rojos',
            'love'          => 'Amor',
            'gold'          => 'Dorado',
            'lavender'      => 'Lavanda',
            'mono'          => 'Monocromo',
            'synthwave'     => 'Costa neón',
            'stadium'       => 'Estadio',
            'pride_sky'     => 'Arcoíris',
            'violet_hearts' => 'Violeta',
            'rooftop'       => 'Azotea',
            'iris'          => 'Iris',
            'lagoon'        => 'Laguna',
            'ember_glow'    => 'Brasa',
            'jade'          => 'Jade',
            'cobalt'        => 'Cobalto',
            'blush'         => 'Rubor',
            'mocha'         => 'Moca',
            'slate'         => 'Pizarra',
            'orchid'        => 'Orquídea',
            'citrus'        => 'Cítrico',
            'arctic'        => 'Ártico',
            'crimson'       => 'Carmesí',
        ],
        // Fotos y videos de visualización única: 0 = hasta cerrarla, o los segundos que se ve. Sin abrir, el archivo se borra
        // a los view_once_days días.
        'view_seconds'      => [0, 3, 5, 10],
        'view_once_days'    => 14,
        'group_max_members' => 256,
        'group_title_max'   => 80,
        'group_description_max' => 500,
        // Mensajes cifrados de extremo a extremo: largo máximo del texto cifrado (base64) y del archivo cifrado.
        'e2ee_body_max'     => 24000,
        'e2ee_file_max'     => 1024 * 1024 * 1024 + 4 * 1024 * 1024,
        // Videos del chat (normales o de visualización única): hasta 1 GB y de cualquier duración (0 = sin límite).
        'video_max_bytes'   => 1024 * 1024 * 1024,
        'video_max_seconds' => 0,
        // «Eliminar almacenamiento del chat»: borrar tus archivos enviados de más de N días.
        'storage_clean_days' => [30, 90],
    ],
    // API v1 de la app móvil: el token vence tras N días sin uso; cada cuenta conserva sus N sesiones más recientes.
    'api' => [
        'token_days'          => 90,
        'max_tokens_per_user' => 20,
        // Tamaño máximo de un cuerpo JSON (los archivos van en multipart/form-data).
        'max_json_bytes'      => 256 * 1024,
    ],
    /*
     * App de iOS. Los enlaces trevix://open/<página>?… abren la app (botón «Abrir en la app» en iPhone y iPad).
     * Con una cuenta de Apple Developer, pon aquí el Team ID: /.well-known/apple-app-site-association publicará
     * el archivo para que los enlaces https de este dominio abran la app directamente (Universal Links).
     */
    'ios' => [
        'scheme'    => 'trevix',
        'bundle_id' => 'com.ondsc.trevix',
        'team_id'   => getenv('TREVIX_APPLE_TEAM_ID') ?: '',
        // Páginas que la app sabe abrir.
        'pages'     => [
            'post.php', 'profile.php', 'artist.php', 'community.php', 'music.php', 'explore.php',
            'event.php', 'events.php', 'g.php', 'messages.php', 'stories.php', 'playlist.php',
            'livekit-live.php', 'livekit-call.php', 'notifications.php', 'wallet.php', 'gifts.php', 'ads.php', 'xmas.php',
        ],
    ],
    'store' => [
        'android' => 'https://play.google.com/store/apps/details?id=com.ondsc.trevix',
        'ios'     => '',
        'early_access' => 'early-access.php',
    ],
    /*
     * App de Android (mismo esquema trevix:// y mismas páginas que iOS). /.well-known/assetlinks.json publica la huella
     * SHA-256 del certificado con el que se firma el APK, y Android abre los enlaces https de este dominio en la app.
     * Las huellas son públicas: la de la clave de firma de Google Play (apps instaladas desde Play) y la de nuestra
     * clave de subida (APK instalados fuera de Play). La clave de firma está solo en los secretos de GitHub.
     */
    'android' => [
        'package' => 'com.ondsc.trevix',
        'sha256'  => [
            '48:AC:C8:87:E6:3B:CA:55:6D:7B:E3:C7:72:C0:A8:57:0F:FB:F8:7F:85:A0:E9:3E:D2:7E:DE:90:11:F9:65:75',
            '18:F0:3C:64:59:6A:BF:06:F6:35:A4:57:CA:50:E8:CF:65:27:DB:DD:66:0E:11:CC:BF:4A:4C:44:7A:F2:34:32',
        ],
    ],
    // Las historias duran 24 horas.
    'story_ttl' => 24 * 60 * 60,
    // Las notas duran 6 horas; como mucho 60 caracteres y una lista de hasta 200 mejores amigos.
    'notes' => [
        'ttl'               => 6 * 60 * 60,
        'max_length'        => 60,
        'close_friends_max' => 200,
    ],
    // Una persona aparece "en línea" si tuvo actividad en los últimos N segundos. La app y la web renuevan la
    // presencia cada ~25 s mientras están en primer plano y avisan al cerrarse (me/presence, api/presence.php).
    'presence_window' => 75,

    // Multimedia pública: local (disco del hosting) o Cloudflare R2. Credenciales en config/r2.credentials.php.
    'storage' => [
        'driver' => 'local', // local | r2
        'cdn_url' => '', // Ej.: https://pub-xxxx.r2.dev o https://cdn.treviix.app
        'remove_local_after_sync' => false,
        'strict' => false, // true = falla la subida si R2 no responde
        'r2' => [
            'account_id' => '',
            'bucket' => 'trevix-media',
            'access_key_id' => '',
            'secret_access_key' => '',
            'public_base_url' => '',
        ],
    ],
];
