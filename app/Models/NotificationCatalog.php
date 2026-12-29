<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Categorías, etiquetas, acciones y textos de sistema de los avisos. */
final class NotificationCatalog
{
    /** Seguimiento de la app: se puede desactivar con notify_followups. */
    public const FOLLOWUPS = ['report_reviewing', 'report_resolved', 'report_dismissed', 'announcement', 'followup'];

    /** Avisos que llevan al estado de la cuenta o a las apelaciones. */
    public const ACCOUNT_STATUS = [
        'warning', 'appeal_accepted', 'appeal_rejected', 'appeal_received', 'account_restricted', 'account_unrestricted',
        'account_suspended', 'account_banned', 'account_restored', 'warning_revoked', 'content_hidden', 'content_removed',
    ];

    public const GROUPS = ['suggest_group', 'group_added', 'group_request', 'group_accepted', 'group_admin', 'group_moderator', 'group_removed'];
    public const STORIES = ['new_story', 'friend_story', 'story_mention', 'story_reaction'];

    /** Filtros de la bandeja. */
    public static function filter(string $filter): ?array
    {
        return match ($filter) {
            'mentions'    => Notification::MENTION_TYPES,
            'comments'    => ['comment', 'reply', 'thread_reply', 'mention', 'story_mention', 'profile_photo_comment', 'comment_like'],
            'follows'     => ['follow', 'follow_accepted', 'subscription'],
            'content'     => ['new_post', 'friend_post', 'new_story', 'friend_story', 'new_note', 'live_started', 'featured', 'share', 'event_going'],
            'communities' => ['community', 'community_request', 'community_accepted', 'community_invite', 'community_comment',
                'community_joined', 'community_role', 'community_staff_alert', 'community_status', 'community_banned',
                'community_unbanned', 'community_post_removed', 'group_added', 'group_request', 'group_accepted',
                'group_admin', 'group_moderator', 'group_removed', 'group_deleted'],
            'suggestions' => ['suggest_user', 'suggest_community', 'suggest_group', 'suggest_post'],
            'system'      => array_merge(Notification::SYSTEM_TYPES, Notification::SONG_TYPES, ['system', 'community_staff_alert']),
            default       => null,
        };
    }

    public const FILTERS = ['all', 'mentions', 'comments', 'follows', 'content', 'communities', 'suggestions', 'system'];

    /** Grupo del aviso en el teléfono. */
    public static function group(string $type): string
    {
        return match (true) {
            $type === 'live_started'                                                    => 'live',
            str_starts_with($type, 'suggest_')                                          => 'suggestions',
            $type === 'system' || in_array($type, Notification::SYSTEM_TYPES, true)
                || in_array($type, Notification::SONG_TYPES, true)                      => 'system',
            str_starts_with($type, 'community') || str_starts_with($type, 'group_')     => 'communities',
            in_array($type, ['comment', 'reply', 'thread_reply', 'mention', 'story_mention', 'profile_photo_comment'], true) => 'comments',
            in_array($type, ['follow', 'follow_accepted', 'follow_request'], true)      => 'follows',
            in_array($type, ['new_post', 'friend_post', 'new_story', 'friend_story', 'new_note'], true) => 'content',
            default                                                                     => 'activity',
        };
    }

    public static function label(string $type, ?string $content): string
    {
        return match (true) {
            $type === 'follow' || $type === 'follow_accepted'        => t('Seguidores'),
            $type === 'follow_request'                               => t('Solicitud de seguimiento'),
            str_ends_with($type, 'like')                             => t('Me gusta'),
            $type === 'comment' || $type === 'profile_photo_comment' => t('Comentario'),
            $type === 'reply' || $type === 'thread_reply'            => t('Respuesta'),
            $type === 'mention' || $type === 'story_mention'         => t('Mención'),
            $type === 'new_story' || $type === 'friend_story' || $type === 'story_reaction' => t('Historia'),
            $type === 'new_note'                                     => t('Nota'),
            $type === 'live_started'                                 => t('En vivo'),
            $type === 'share'                                        => t('Compartido'),
            $type === 'suggest_user'                                 => t('Sugerencia de amistad'),
            $type === 'suggest_community'                            => t('Comunidad sugerida'),
            $type === 'suggest_group'                                => t('Grupo sugerido'),
            $type === 'suggest_post'                                 => t('Para ti'),
            $type === 'new_post' || $type === 'friend_post'          => match ($content) {
                'reel', 'video' => t('Nuevo video'),
                'photo', 'album' => t('Nueva foto'),
                'poll'          => t('Encuesta'),
                'event'         => t('Evento'),
                'song'          => t('Música'),
                default         => t('Nueva publicación'),
            },
            str_starts_with($type, 'community')                      => t('Comunidad'),
            str_starts_with($type, 'group_')                         => t('Grupo'),
            str_starts_with($type, 'account_') || $type === 'warning' || $type === 'warning_revoked' => t('Tu cuenta'),
            str_starts_with($type, 'content_')                       => t('Tu contenido'),
            str_starts_with($type, 'report_')                        => t('Tus reportes'),
            str_starts_with($type, 'appeal_')                        => t('Apelación'),
            $type === 'support_closed'                               => t('Soporte'),
            $type === 'announcement'                                 => t('Anuncio de TREVIX'),
            $type === 'followup'                                     => t('Lo que te perdiste'),
            $type === 'birthday'                                     => t('Feliz cumpleaños'),
            in_array($type, Notification::WALLET_TYPES, true) || $type === 'gift' => t('Monedero'),
            in_array($type, Notification::SYSTEM_TYPES, true) || $type === 'system' => t('Sistema'),
            default                                                  => t('Actividad'),
        };
    }

    /** Acciones rápidas disponibles en el aviso del teléfono. @return list<string> */
    public static function actions(array $n): array
    {
        $type = (string) $n['type'];
        $post = !empty($n['post_id']);
        $comment = !empty($n['comment_id']);
        return match (true) {
            $type === 'follow_request'                                         => ['accept', 'reject'],
            in_array($type, ['comment', 'reply', 'thread_reply', 'mention'], true) && $post && $comment => ['comment_reply', 'comment_like', 'read'],
            in_array($type, ['new_post', 'friend_post', 'community', 'suggest_post', 'mention', 'share'], true) && $post
                => $type === 'suggest_post' ? ['like', 'not_interested', 'read'] : ['like', 'read'],
            $type === 'follow' || $type === 'suggest_user'                     => !empty($n['actor_following'])
                ? ['read']
                : ($type === 'suggest_user' ? ['follow', 'not_interested'] : ['follow', 'read']),
            in_array($type, ['suggest_community', 'suggest_group'], true)      => empty($n['joined']) ? ['join', 'not_interested'] : ['read'],
            $type === 'community_invite'                                       => empty($n['joined']) ? ['join', 'read'] : ['read'],
            in_array($type, ['community_request', 'group_request'], true)      => ['accept', 'reject', 'read'],
            default                                                            => ['read'],
        };
    }

    public static function actionLabel(string $action, string $type): string
    {
        return match ($action) {
            'like', 'comment_like' => t('Me gusta'),
            'comment_reply'        => t('Responder'),
            'follow'               => $type === 'follow' ? t('Seguir también') : t('Seguir'),
            'join'                 => t('Unirse'),
            'accept'               => t('Aceptar'),
            'reject'               => t('Rechazar'),
            'not_interested'       => t('No me interesa'),
            default                => t('Marcar como leído'),
        };
    }

    /** Tipo de contenido de la publicación de una fila de Notification::LIST_SQL. */
    public static function content(array $r): ?string
    {
        $type = (string) $r['type'];
        if (in_array($type, self::STORIES, true)) {
            return match ($r['story_media'] ?? null) {
                'image' => 'photo',
                'video' => !empty($r['story_live']) ? 'photo' : 'video',
                'text'  => 'text',
                default => null,
            };
        }
        if ($type === 'live_started') {
            return 'live';
        }
        if ($r['post_id'] === null) {
            return null;
        }
        if (!empty($r['post_shared'])) {
            return 'share';
        }
        if (!empty($r['post_event'])) {
            return 'event';
        }
        if (!empty($r['post_poll'])) {
            return 'poll';
        }
        $media = (string) ($r['post_media_type'] ?? '');
        $count = (int) ($r['post_media_count'] ?? 0);
        if ($media === 'video') {
            $w = (int) ($r['video_w'] ?? 0);
            $h = (int) ($r['video_h'] ?? 0);
            return $w > 0 && $h > $w ? 'reel' : 'video';
        }
        if ($media === 'image') {
            return $count > 1 ? 'album' : 'photo';
        }
        return match (true) {
            ($r['post_gif'] ?? null) === 'gif'          => 'gif',
            ($r['post_gif'] ?? null) === 'sticker'      => 'sticker',
            !empty($r['post_song'])                     => 'song',
            !empty($r['post_life'])                     => 'life',
            ($r['post_format'] ?? '') === 'thread'      => 'thread',
            default                                     => 'text',
        };
    }

    public static function postText(?string $content, int $count): string
    {
        return match ($content) {
            'reel'    => t('publicó un reel nuevo.'),
            'video'   => t('publicó un video nuevo.'),
            'photo'   => t('publicó una foto nueva.'),
            'album'   => t('publicó un álbum de {n} fotos.', ['n' => $count]),
            'gif'     => t('publicó un GIF.'),
            'sticker' => t('publicó un sticker.'),
            'poll'    => t('creó una encuesta.'),
            'event'   => t('creó un evento.'),
            'song'    => t('compartió una canción.'),
            'thread'  => t('publicó un hilo nuevo.'),
            'life'    => t('compartió un acontecimiento importante.'),
            'share'   => t('compartió una publicación.'),
            default   => t('publicó algo nuevo.'),
        };
    }

    public static function communityPostText(?string $content, array $vars): string
    {
        return match ($content) {
            'reel', 'video'  => t('publicó un video en «{community}».', $vars),
            'photo', 'album' => t('publicó fotos en «{community}».', $vars),
            'poll'           => t('creó una encuesta en «{community}».', $vars),
            'event'          => t('creó un evento en «{community}».', $vars),
            default          => t('publicó en «{community}».', $vars),
        };
    }

    /** Texto de los avisos nuevos; null si el tipo lo resuelve Notification. */
    public static function text(string $type, array $r, array $meta, ?string $content): ?string
    {
        $community = ['community' => (string) ($meta['name'] ?? $r['community_name'] ?? $r['post_community_name'] ?? t('una comunidad'))];
        $group = ['group' => (string) ($meta['name'] ?? $r['group_title'] ?? 'TREVIX')];
        $inCommunity = !empty($r['post_community_name']);
        $what = ['what' => self::noun($content)];

        return match ($type) {
            'like'                  => $inCommunity
                ? t('le ha gustado tu publicación en «{community}».', $community)
                : t('le ha gustado {what}.', $what),
            'comment'               => $inCommunity
                ? t('ha comentado tu publicación en «{community}».', $community)
                : t('ha comentado {what}.', $what),
            'reply'                 => $inCommunity
                ? t('ha respondido a tu comentario en «{community}».', $community)
                : t('ha respondido a tu comentario.'),
            'thread_reply'          => t('respondió en la conversación de tu comentario.'),
            'mention'               => $r['comment_id'] !== null ? t('te ha mencionado en un comentario.') : t('te ha mencionado en una publicación.'),
            'share'                 => t('ha compartido {what}.', $what),
            'follow'                => t('empezó a seguirte.'),
            'community'             => self::communityPostText($content, $community),
            'community_comment'     => t('comentó en una conversación de «{community}».', $community),
            'community_joined'      => t('se unió a «{community}».', $community),
            'community_role'        => !empty($meta['on'])
                ? t('te nombró moderador de «{community}».', $community)
                : t('cambió tu rol en «{community}».', $community),
            'community_banned'      => t('te informa que te vetaron de «{community}».', $community),
            'community_unbanned'    => t('te informa que ya puedes volver a unirte a «{community}».', $community),
            'community_post_removed'=> t('te informa que retiraron tu publicación de «{community}».', $community),
            'group_moderator'       => t('te nombró moderador de «{group}».', $group),
            'group_removed'         => t('te informa que ya no formas parte de «{group}».', $group),
            'group_deleted'         => ($meta['action'] ?? '') === 'deleted'
                ? t('te informa que el grupo «{group}» se eliminó por completo sin sanciones.', $group)
                : t('te informa que el creador cerró el grupo «{group}».', $group),
            'new_post', 'friend_post' => self::postText($content, (int) ($r['post_media_count'] ?? 0)),
            'new_story', 'friend_story' => match ($content) {
                'video' => t('subió un video a su historia.'),
                'photo' => t('subió una foto a su historia.'),
                'text'  => t('compartió una historia de texto.'),
                default => t('subió una historia nueva.'),
            },
            'live_started'          => ($r['live_status'] ?? '') === 'active' ? t('está en vivo ahora.') : t('estuvo en vivo. La transmisión ya terminó.'),
            'suggest_user'          => match (true) {
                (int) ($r['mutual_count'] ?? 0) === 1 => t('podría interesarte. La sigue 1 persona que tú sigues.'),
                (int) ($r['mutual_count'] ?? 0) > 1   => t('podría interesarte. La siguen {n} personas que tú sigues.', ['n' => (int) $r['mutual_count']]),
                default                               => t('podría interesarte conectar en TREVIX.'),
            },
            'suggest_community'     => t('te recomienda la comunidad «{community}» · {n} miembros.', $community + ['n' => (int) ($r['community_members'] ?? 0)]),
            'suggest_group'         => t('te recomienda el grupo «{group}» · {n} miembros.', $group + ['n' => (int) ($r['group_members'] ?? 0)]),
            'suggest_post'          => match ($content) {
                'reel', 'video'  => t('publicó un video que te puede interesar.'),
                'photo', 'album' => t('publicó fotos que te pueden interesar.'),
                default          => t('publicó algo que te puede interesar.'),
            },
            'content_hidden'        => t('ocultó una de tus publicaciones por incumplir las normas.'),
            'content_restored'      => t('volvió a publicar tu contenido.'),
            'content_removed'       => match ($meta['what'] ?? 'post') {
                'comment' => t('eliminó uno de tus comentarios por incumplir las normas.'),
                'story'   => t('eliminó una de tus historias por incumplir las normas.'),
                'message' => t('eliminó uno de tus mensajes por incumplir las normas.'),
                default   => t('eliminó una de tus publicaciones por incumplir las normas.'),
            },
            'account_restricted'    => t('restringió temporalmente tu cuenta.'),
            'account_unrestricted'  => t('levantó la restricción de tu cuenta.'),
            'account_suspended'     => t('suspendió tu cuenta.'),
            'account_banned'        => t('baneó tu cuenta.'),
            'account_restored'      => t('reactivó tu cuenta. Bienvenido de nuevo.'),
            'warning_revoked'       => t('retiró una de tus advertencias.'),
            'role_changed'          => match ($meta['role'] ?? 'user') {
                'admin'     => t('te nombró administrador de TREVIX.'),
                'moderator' => t('te nombró moderador de TREVIX.'),
                default     => t('cambió tu rol a cuenta normal.'),
            },
            'verified_granted'      => t('verificó tu cuenta: la insignia ya aparece junto a tu nombre.'),
            'verified_removed'      => t('retiró la verificación de tu cuenta.'),
            'community_status'      => match ($meta['action'] ?? '') {
                'suspend'  => t('suspendió la comunidad «{community}».', $community),
                'restore'  => t('reactivó la comunidad «{community}».', $community),
                'delete'   => t('eliminó la comunidad «{community}».', $community),
                'verify'   => t('verificó la comunidad «{community}».', $community),
                default    => t('retiró la verificación de «{community}».', $community),
            },
            'report_reviewing'      => t('está revisando tu reporte.'),
            'report_resolved'       => t('revisó tu reporte y tomó medidas. Gracias por avisar.'),
            'report_dismissed'      => t('revisó tu reporte y no encontró una infracción.'),
            'appeal_received'       => t('recibió tu apelación. Te avisaremos cuando la revisemos.'),
            'support_closed'        => t('cerró tu consulta de soporte.'),
            'announcement'          => t('publicó un anuncio: {title}', ['title' => (string) ($meta['title'] ?? 'TREVIX')]),
            'birthday'              => t('te desea un feliz cumpleaños. Abre tu carta.'),
            'followup'              => t('tiene novedades para ti: {n} avisos sin ver.', ['n' => (int) ($meta['count'] ?? 0)]),
            'system'                => isset($meta['title']) ? (string) $meta['title'] : null,
            default                 => null,
        };
    }

    private static function noun(?string $content): string
    {
        return match ($content) {
            'reel'    => t('tu reel'),
            'video'   => t('tu video'),
            'photo'   => t('tu foto'),
            'album'   => t('tu álbum'),
            'poll'    => t('tu encuesta'),
            'event'   => t('tu evento'),
            'thread'  => t('tu hilo'),
            default   => t('tu publicación'),
        };
    }

    /** Extracto de los avisos nuevos. */
    public static function excerpt(string $type, array $r, array $meta): ?string
    {
        $parts = [];
        if (!empty($meta['reason'])) {
            $parts[] = t('Motivo: {reason}', ['reason' => (string) $meta['reason']]);
        }
        if (!empty($meta['until'])) {
            $parts[] = t('Hasta el {date}', ['date' => date('d/m/Y H:i', (int) strtotime((string) $meta['until']))]);
        }
        if (!empty($meta['body'])) {
            $parts[] = (string) $meta['body'];
        }
        if ($parts !== []) {
            return implode(' · ', $parts);
        }
        return match ($type) {
            'live_started'                 => $r['live_title'] ?? null,
            'new_story', 'friend_story', 'story_mention' => $r['story_body'] ?? null,
            'community', 'like', 'share', 'featured' => ($r['post_body'] ?? null) ?: (($r['post_event_title'] ?? null) ?: ($r['post_song_title'] ?? null)),
            'suggest_community'            => $r['community_description'] ?? null,
            'suggest_group'                => $r['group_description'] ?? null,
            'community_staff_alert'        => $r['staff_alert'] ?? null,
            'report_reviewing', 'report_resolved', 'report_dismissed' => isset($meta['target'])
                ? t(Report::TYPES[$meta['target']] ?? 'Publicación') : null,
            default                        => null,
        };
    }
}
