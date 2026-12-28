import 'package:flutter/cupertino.dart';
import '../../widgets/tx_motion.dart';
import '../../widgets/tx_refresh.dart';
import '../../widgets/emoji_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/background.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/livekit_nav.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/push.dart';
import '../../core/routes.dart';
import '../../core/events.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/follow_button.dart';
import '../../widgets/rich_body.dart';
import '../../widgets/skeleton.dart';
import 'notification_swipe_tile.dart';
import '../ads/ads_screen.dart';
import '../home/home_shell.dart';
import '../music/artist_screen.dart';
import '../settings/account_status_screen.dart';
import '../settings/verification_screen.dart';
import '../profile/profile_photo_viewer.dart';
import '../wallet/collaborator_screen.dart';
import '../wallet/gifts_screen.dart';
import '../wallet/wallet_screen.dart';
import '../xmas/xmas_tree_screen.dart';
import 'follow_requests_screen.dart';
import '../explore/suggestions_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'all';
  final Map<String, Paged<NotificationItem>> _lists = {};
  final _scroll = ScrollController();
  bool _skeletonHold = true;

  Paged<NotificationItem> get _list => _lists.putIfAbsent(
        _filter,
        () => Paged<NotificationItem>('notifications', NotificationItem.fromJson, query: {'filter': _filter}, onMeta: (meta) {
          if (meta['counts'] is Map && mounted) context.read<AppState>().setCounts(asMap(meta['counts']));
          final seen = _lists[_filter]?.items;
          if (seen != null && seen.isNotEmpty) BackgroundNotices.markSeen(notificationId: seen.first.id);
          AndroidPush.clearActivity();
        }),
      );

  @override
  void initState() {
    super.initState();
    tabReselect.addListener(_onReselect);
    activityPulse.addListener(_onActivityPulse);
    // Antes no se llamaba a refresh(): la pestaña se quedaba en «Cargando…» hasta un pull o un push.
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureLoaded());
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _skeletonHold = false);
    });
  }

  void _ensureLoaded() {
    if (!mounted) return;
    final list = _list;
    if (!list.loaded && !list.loading) list.refresh();
  }

  void _setFilter(String filter) {
    if (_filter == filter) return;
    setState(() => _filter = filter);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureLoaded());
  }

  @override
  void dispose() {
    activityPulse.removeListener(_onActivityPulse);
    tabReselect.removeListener(_onReselect);
    _scroll.dispose();
    for (final l in _lists.values) {
      l.dispose();
    }
    super.dispose();
  }

  void _onActivityPulse() {
    if (!mounted) return;
    _list.refresh();
  }

  void _onReselect() {
    if (tabReselect.value != 3) return;
    if (_scroll.hasClients && _scroll.offset > 10) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
    } else {
      _list.refresh();
    }
  }

  Future<void> _readAll() async {
    try {
      await api.post('notifications/read-all');
      for (final l in _lists.values) {
        for (final n in l.items) {
          n.read = true;
        }
        l.changed();
      }
      if (mounted) {
        context.read<AppState>().refreshCounts();
        toast(context, tr('Todo marcado como leído.'));
      }
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _delete(NotificationItem n) async {
    _list.remove((x) => x.id == n.id);
    try {
      await api.delete('notifications/${n.id}');
      if (mounted) context.read<AppState>().refreshCounts();
    } catch (e) {
      // Si ya no existe en el servidor, dejamos la lista local sin ella.
      if (e is ApiException && (e.status == 404 || e.code == 'not_found')) {
        if (mounted) context.read<AppState>().refreshCounts();
        return;
      }
      if (mounted) toastError(context, e);
      _list.refresh();
    }
  }

  Future<void> _notInterested(NotificationItem n) async {
    try {
      await api.post('notifications/${n.id}/not-interested');
      _list.remove((x) => x.id == n.id);
      if (mounted) toast(context, tr('Ocultamos este contenido de tu feed.'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _mute(NotificationItem n) async {
    final actorId = n.actor?.id;
    try {
      await api.post('notifications/${n.id}/mute');
      if (actorId != null) {
        _list.remove((x) => x.actor?.id == actorId);
      } else {
        _list.remove((x) => x.id == n.id);
      }
      if (mounted) {
        context.read<AppState>().refreshCounts();
        toast(context, tr('Desactivaste los avisos de esta persona.'));
      }
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  void _moreMenu(NotificationItem n) {
    // Tras cerrar el swipe, abrir el sheet en el siguiente frame para que el gesto no lo cancele.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      actionSheet(context, [
        if (n.postId != null && n.postId! > 0)
          SheetAction(tr('No me interesa'), CupertinoIcons.eye_slash, () => _notInterested(n)),
        if (n.actor != null)
          SheetAction(tr('Desactivar notificaciones'), CupertinoIcons.bell_slash, () => _mute(n)),
        SheetAction(tr('Eliminar'), CupertinoIcons.trash, () => _delete(n), destructive: true),
      ], title: tr('Más opciones'));
    });
  }

  Future<void> _open(NotificationItem n) async {
    final wasUnread = !n.read;
    setState(() => n.read = true);
    Json target = {};
    try {
      final res = await api.post('notifications/${n.id}/read');
      target = asMap(res.map['target']);
      if (wasUnread && mounted) context.read<AppState>().refreshCounts();
    } catch (_) {}
    if (!mounted) return;
    if (n.isMusic) {
      if (n.type == 'song_approved' && n.songId != null && n.songId! > 0) {
        openSong(context, n.songId!);
      } else {
        push(context, const ArtistScreen());
      }
      return;
    }
    if (n.type == 'warning') {
      push(context, const AccountStatusScreen());
      return;
    }
    if (n.isEntityVerification) {
      final e = n.entity ?? const <String, dynamic>{};
      final kind = asStrOrNull(target['entity_kind']) ?? asStr(e['kind']);
      final slug = asStrOrNull(target['entity_slug']) ?? asStrOrNull(e['slug']);
      final id = asIntOrNull(target['entity_id']) ?? asIntOrNull(e['id']);
      if (kind == 'community' && slug != null && slug.isNotEmpty) {
        openCommunity(context, slug);
      } else if (kind == 'group' && id != null && id > 0) {
        openChat(context, id);
      }
      return;
    }
    if (n.type == 'verification_approved') {
      final app = context.read<AppState>();
      await app.refreshMe();
      if (!mounted) return;
      final me = app.me;
      if (me != null) {
        openProfile(context, me.user.username);
      } else {
        push(context, const VerificationScreen());
      }
      return;
    }
    if (n.type.startsWith('verification_')) {
      push(context, const VerificationScreen());
      return;
    }
    if (n.type.startsWith('topup_') || n.type.startsWith('withdrawal_') || n.type == 'wallet_adjusted') {
      push(context, const WalletScreen());
      return;
    }
    if (n.type == 'subscription') {
      push(context, const SubscribersScreen());
      return;
    }
    if (n.type == 'collaborator_enabled') {
      push(context, const CollaboratorScreen());
      return;
    }
    if (n.type == 'gift') {
      push(context, const GiftsScreen(tab: 'received'));
      return;
    }
    if (n.type == 'xmas_gift' || n.type == 'xmas_open') {
      await openXmasTree(context);
      return;
    }
    if (n.type.startsWith('ad_')) {
      push(context, const AdsScreen(mine: true));
      return;
    }
    if (n.type == 'profile_photo_like' || n.type == 'profile_photo_comment') {
      final me = context.read<AppState>().me;
      final kind = asStr(target['photo_kind'], 'avatar');
      if (me != null) {
        final pages = <ProfilePhotoPage>[];
        if (kind == 'cover' && (me.user.coverUrl ?? '').isNotEmpty) {
          pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.cover, url: me.user.coverUrl!, label: tr('Foto de portada')));
        } else if ((me.user.avatarUrl ?? '').isNotEmpty) {
          pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.avatar, url: me.user.avatarUrl!, label: tr('Foto de perfil')));
        }
        if (pages.isNotEmpty) {
          await openProfilePhotos(context, user: me.user, pages: pages, initialIndex: 0, isOwn: true);
          return;
        }
      }
    }
    final storyOwner = asStrOrNull(target['username']) ?? n.actor?.username;
    if ((n.type == 'new_story' || n.type == 'story_reaction') && storyOwner != null) {
      openUserStories(context, storyOwner);
      return;
    }
    if (n.type == 'note_like') {
      final u = n.actor?.username;
      if (u != null) {
        openProfile(context, u);
        return;
      }
    }
    if (n.type == 'live_started') {
      final sid = asIntOrNull(target['ref_id']) ?? asIntOrNull(target['session_id']) ?? n.refId ?? 0;
      final host = n.actor?.username ?? asStrOrNull(target['username']);
      if (sid > 0 || (host ?? '').isNotEmpty) {
        await openLiveSession(context, sid, title: n.actor?.displayName, hostUsername: host);
        return;
      }
    }
    if (n.type == 'suggest_user') {
      push(context, const SuggestionsScreen());
      return;
    }
    if (n.type == 'suggest_community') {
      final slug = asStrOrNull(target['community_slug']);
      if (slug != null) {
        openCommunity(context, slug);
        return;
      }
    }
    if (n.type == 'suggest_group') {
      final code = asStrOrNull(target['group_invite_code']);
      if (code != null && code.isNotEmpty) {
        openGroupInvite(context, code);
        return;
      }
    }
    if (n.type == 'group_added' ||
        n.type == 'group_request' ||
        n.type == 'group_accepted' ||
        n.type == 'group_admin') {
      final cid = asIntOrNull(target['ref_id']) ?? n.refId ?? 0;
      if (cid > 0) {
        openChat(context, cid);
        return;
      }
    }
    final postId = asIntOrNull(target['post_id']) ?? n.postId;
    final slug = asStrOrNull(target['community_slug']);
    final username = asStrOrNull(target['username']) ?? n.actor?.username;
    if (postId != null && postId > 0) {
      openPost(context, postId, comment: n.commentId != null);
    } else if (slug != null) {
      openCommunity(context, slug);
    } else if (username != null) {
      openProfile(context, username);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final followRequests = context.select<AppState, int>((s) => s.counts.followRequests);
    return Scaffold(
      appBar: GlassBar(
        title: tr('Notificaciones'),
        showBack: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton(
              onPressed: _readAll,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(tr('Marcar como Leido'), style: Tx.body(12.5, weight: FontWeight.w700, color: Tx.accent)),
            ),
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 700) list.loadMore();
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            TxSliverRefresh(
              onRefresh: () async {
                await Future.wait([
                  list.refresh(),
                  if (mounted) context.read<AppState>().refreshCounts(),
                ]);
              },
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(children: [
                  PillChip(label: tr('Todas'), selected: _filter == 'all', onTap: () => _setFilter('all')),
                  const SizedBox(width: 8),
                  PillChip(label: tr('Menciones'), icon: CupertinoIcons.at, selected: _filter == 'mentions', onTap: () => _setFilter('mentions')),
                ]),
              ),
            ),
            if (followRequests > 0)
              SliverToBoxAdapter(
                child: Panel(
                  gradient: true,
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  padding: const EdgeInsets.all(14),
                  onTap: () => push(context, const FollowRequestsScreen()),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(gradient: Tx.brand, shape: BoxShape.circle),
                      child: const Icon(CupertinoIcons.person_badge_plus_fill, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Solicitudes de seguimiento'), style: Tx.body(15, weight: FontWeight.w600)),
                        Text(plural(followRequests, 'solicitud pendiente', 'solicitudes pendientes'), style: Tx.body(13, color: Tx.muted)),
                      ]),
                    ),
                    CountBadge(followRequests),
                    const SizedBox(width: 6),
                    Icon(CupertinoIcons.chevron_forward, color: Tx.subtle, size: 18),
                  ]),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 6)),
            ListenableBuilder(
              listenable: list,
              builder: (context, _) => TxSliverFade(
                state: _skeletonHold || (list.items.isEmpty && list.error == null && (!list.loaded || list.loading))
                    ? 'loading'
                    : (list.items.isEmpty ? 'empty-$_filter' : 'list-$_filter'),
                sliver: _NotificationGroupedSliver(
                  list: list,
                  skeleton: _skeletonHold,
                  filter: _filter,
                  onOpen: _open,
                  onDelete: _delete,
                  onMore: _moreMenu,
                ),
              ),
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 120)),
          ],
        ),
      ),
    );
  }
}

String _notificationSectionLabel(DateTime? createdAt) {
  if (createdAt == null) return tr('Anteriores');
  final now = DateTime.now();
  final local = createdAt.toLocal();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final daysAgo = today.difference(day).inDays;
  if (daysAgo <= 0) return tr('Hoy');
  if (daysAgo == 1) return tr('Ayer');
  if (daysAgo <= 7) return tr('Últimos 7 días');
  return tr('Anteriores');
}

class _NotificationGroupedSliver extends StatelessWidget {
  const _NotificationGroupedSliver({
    required this.list,
    required this.filter,
    required this.onOpen,
    required this.onDelete,
    required this.onMore,
    this.skeleton = false,
  });

  final Paged<NotificationItem> list;
  final String filter;
  final bool skeleton;
  final Future<void> Function(NotificationItem) onOpen;
  final Future<void> Function(NotificationItem) onDelete;
  final void Function(NotificationItem) onMore;

  @override
  Widget build(BuildContext context) {
    if (skeleton) return const SliverToBoxAdapter(child: NotificationSkeletonList(count: 9));
    if (list.isPrivate && list.items.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    if (list.items.isEmpty) {
      if (list.error != null) {
        return SliverToBoxAdapter(child: ErrorState(error: list.error!, onRetry: list.retry));
      }
      if (!list.loaded || list.loading) {
        return const SliverToBoxAdapter(child: NotificationSkeletonList(count: 9));
      }
      return SliverToBoxAdapter(
        child: EmptyState(
          icon: filter == 'mentions' ? CupertinoIcons.at : CupertinoIcons.bell,
          title: filter == 'mentions' ? tr('Sin menciones') : tr('Todo al día'),
          message: filter == 'mentions' ? tr('Cuando alguien te mencione, aparecerá aquí.') : tr('Aquí verás los me gusta, comentarios y nuevos seguidores.'),
        ),
      );
    }

    final order = [tr('Hoy'), tr('Ayer'), tr('Últimos 7 días'), tr('Anteriores')];
    final buckets = <String, List<NotificationItem>>{};
    for (final n in list.items) {
      final label = _notificationSectionLabel(n.createdAt);
      buckets.putIfAbsent(label, () => []).add(n);
    }
    final sections = <(String, List<NotificationItem>)>[
      for (final label in order)
        if (buckets[label]?.isNotEmpty ?? false) (label, buckets[label]!),
    ];

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          var cursor = 0;
          for (final (title, items) in sections) {
            if (index == cursor) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Text(title, style: Tx.display(15, weight: FontWeight.w700, color: Tx.muted)),
              );
            }
            cursor++;
            for (var i = 0; i < items.length; i++) {
              if (index == cursor) {
                final n = items[i];
                final tile = _NotificationTile(item: n, onTap: () => onOpen(n));
                return TxEntrance(
                  key: ValueKey('notif-swipe-${n.id}'),
                  id: 'notif-${n.id}',
                  index: index < 8 ? index : 0,
                  offset: 10,
                  child: NotificationSwipeTile(
                    onDelete: () => onDelete(n),
                    onMore: () => onMore(n),
                    child: tile,
                  ),
                );
              }
              cursor++;
            }
          }
          if (index == cursor && list.error != null) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Center(child: SoftButton(label: tr('Reintentar'), icon: CupertinoIcons.refresh, onPressed: list.retry)),
            );
          }
          if (index == cursor && list.hasMore) {
            return list.loading
                ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: NotificationRowSkeleton())
                : const SizedBox.shrink();
          }
          return null;
        },
        childCount: sections.fold<int>(sections.length, (sum, s) => sum + s.$2.length) + (list.error != null || list.hasMore ? 1 : 0),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  static IconData _icon(String type) => switch (type) {
        'like' || 'profile_photo_like' || 'comment_like' || 'note_like' => CupertinoIcons.heart_fill,
        'comment' || 'reply' || 'profile_photo_comment' => CupertinoIcons.chat_bubble_fill,
        'mention' || 'story_mention' => CupertinoIcons.at,
        'story_reaction' => CupertinoIcons.smiley_fill,
        'share' => CupertinoIcons.arrow_2_squarepath,
        'follow' || 'follow_accepted' || 'suggest_user' => CupertinoIcons.person_fill,
        'community_request' || 'community_accepted' || 'community_invite' || 'community_staff_alert' || 'suggest_community' => CupertinoIcons.person_3_fill,
        'group_added' || 'group_request' || 'group_accepted' || 'group_admin' || 'suggest_group' => CupertinoIcons.chat_bubble_2_fill,
        'suggest_post' => CupertinoIcons.sparkles,
        'friend_post' => CupertinoIcons.bell_fill,
        'song_approved' => CupertinoIcons.checkmark_alt,
        'song_rejected' || 'song_removed' => CupertinoIcons.xmark,
        'warning' => CupertinoIcons.exclamationmark,
        'verification_approved' || 'entity_verification_approved' => CupertinoIcons.checkmark_seal_fill,
        'verification_rejected' || 'entity_verification_rejected' => CupertinoIcons.xmark,
        'appeal_accepted' => CupertinoIcons.checkmark_shield_fill,
        'appeal_rejected' => CupertinoIcons.xmark_shield_fill,
        'follow_request' => CupertinoIcons.person_badge_plus_fill,
        'event_going' => CupertinoIcons.calendar,
        'featured' => CupertinoIcons.star_circle_fill,
        'community' => CupertinoIcons.person_3_fill,
        'subscription' => CupertinoIcons.star_fill,
        'topup_approved' || 'withdrawal_paid' || 'wallet_adjusted' => CupertinoIcons.money_dollar,
        'topup_rejected' || 'withdrawal_rejected' => CupertinoIcons.xmark,
        'collaborator_enabled' => CupertinoIcons.star_circle_fill,
        'gift' => CupertinoIcons.gift_fill,
        'new_post' => CupertinoIcons.bell_fill,
        'new_note' => CupertinoIcons.doc_text_fill,
        'new_story' => CupertinoIcons.circle_grid_hex_fill,
        'live_started' => CupertinoIcons.dot_radiowaves_left_right,
        'ad_approved' || 'ad_finished' => CupertinoIcons.speaker_2_fill,
        'ad_rejected' => CupertinoIcons.speaker_slash_fill,
        _ => CupertinoIcons.bell_fill,
      };

  static List<Color> _colors(String type) => switch (type) {
        'like' || 'profile_photo_like' || 'comment_like' || 'note_like' => const [Tx.danger, Color(0xFFEC4899)],
        'comment' || 'reply' || 'mention' || 'story_mention' || 'profile_photo_comment' => const [Tx.blue, Tx.cyan],
        'story_reaction' => const [Color(0xFFF97316), Color(0xFFEC4899)],
        'share' => const [Tx.success, Color(0xFF0EA5E9)],
        'song_approved' => const [Tx.success, Color(0xFF14B8A6)],
        'song_rejected' || 'song_removed' || 'warning' || 'verification_rejected' || 'entity_verification_rejected' || 'appeal_rejected' || 'topup_rejected' || 'withdrawal_rejected' =>
          const [Tx.warning, Tx.danger],
        'verification_approved' || 'entity_verification_approved' => const [Tx.blue, Tx.cyan],
        'appeal_accepted' => const [Tx.success, Color(0xFF14B8A6)],
        'subscription' || 'collaborator_enabled' => const [Tx.warning, Color(0xFFF97316)],
        'topup_approved' || 'withdrawal_paid' || 'wallet_adjusted' => const [Tx.success, Color(0xFF14B8A6)],
        'gift' => const [Color(0xFFF59E0B), Color(0xFFEC4899)],
        'live_started' => const [Color(0xFFE11D48), Color(0xFFF97316)],
        'group_added' || 'group_request' || 'group_accepted' || 'group_admin' || 'suggest_group' => const [Tx.blue, Tx.cyan],
        'suggest_post' => const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
        'friend_post' => const [Tx.purple500, Tx.blue],
        'ad_approved' || 'ad_finished' => const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
        'ad_rejected' => const [Tx.warning, Tx.danger],
        _ => const [Tx.purple500, Tx.blue],
      };

  @override
  Widget build(BuildContext context) {
    final actor = item.actor;
    final entity = item.entity;
    final system = actor == null && !item.isMusic;
    final thumbUrl = entity != null ? null : item.thumbUrl;
    final colors = _colors(item.type);
    final badge = Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(gradient: LinearGradient(colors: colors), shape: BoxShape.circle, border: Border.all(color: Tx.bg, width: 2)),
      child: Icon(_icon(item.type), color: Colors.white, size: 11),
    );
    // Opaco: si el tinte es semitransparente, se ven «Más» / «Eliminar» detrás sin deslizar.
    final bg = item.read ? Tx.bg : Color.alphaBlend(Tx.alpha(Tx.purple, .10), Tx.bg);
    return Material(
      color: bg,
      // El swipe envuelve con otro Material; aquí el tinte de no leído.
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 50,
              height: 50,
              child: Stack(clipBehavior: Clip.none, children: [
                if (actor != null)
                  Avatar(user: actor, size: 46, onTap: () => openProfile(context, actor.username))
                else if (entity != null)
                  _EntityAvatar(entity: entity, colors: colors)
                else
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(gradient: LinearGradient(colors: colors), shape: BoxShape.circle),
                    child: Icon(system ? CupertinoIcons.shield_lefthalf_fill : CupertinoIcons.music_note_2, color: Colors.white, size: 22),
                  ),
                Positioned(right: 0, bottom: 0, child: badge),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                  TextSpan(style: Tx.body(14.5, height: 1.35), children: [
                    if (actor != null) TextSpan(style: const TextStyle(fontWeight: FontWeight.w700), children: emojiSpans(actor.displayName, style: Tx.body(14.5, weight: FontWeight.w700, height: 1.35))),
                    if (system) const TextSpan(text: 'TREVIX', style: TextStyle(fontWeight: FontWeight.w700)),
                    if (actor != null || system) const TextSpan(text: ' '),
                    ...emojiSpans(item.text, style: Tx.body(14.5, height: 1.35)),
                    TextSpan(text: '  ${timeAgo(item.createdAt)}', style: Tx.body(12.5, color: Tx.subtle)),
                  ]),
                ),
                if (item.excerpt != null && item.excerpt!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  TxEmojiText(plainText(item.excerpt!), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: Tx.muted, height: 1.35)),
                ],
                if ((item.type == 'follow' || item.type == 'suggest_user') && actor != null) ...[
                  const SizedBox(height: 8),
                  FollowButton(user: actor, height: 32),
                ],
              ]),
            ),
            if (thumbUrl != null) ...[
              const SizedBox(width: 10),
              NetImage(thumbUrl, width: 48, height: 48, radius: 10),
            ],
            if (thumbUrl == null && !item.read)
              Container(
                margin: const EdgeInsets.only(left: 8, top: 6),
                width: 9,
                height: 9,
                decoration: BoxDecoration(gradient: Tx.brand, shape: BoxShape.circle),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Foto del grupo (círculo) o de la comunidad (cuadro redondeado) en avisos de verificado.
class _EntityAvatar extends StatelessWidget {
  const _EntityAvatar({required this.entity, required this.colors});

  final Json entity;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final isGroup = asStr(entity['kind']) == 'group';
    final url = asStrOrNull(entity['avatar_url']);
    final radius = isGroup ? 23.0 : Tx.radiusMd;
    if (url != null && url.isNotEmpty) {
      return NetImage(url, width: 46, height: 46, radius: radius);
    }
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(radius)),
      child: Icon(isGroup ? CupertinoIcons.chat_bubble_2_fill : CupertinoIcons.person_3_fill, color: Colors.white, size: 22),
    );
  }
}
