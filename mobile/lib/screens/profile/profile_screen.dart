import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/adult_consent.dart';
import '../../core/api.dart';
import '../../core/audio.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/livekit_api.dart';
import '../../core/livekit_nav.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/collaborator_card.dart';
import '../../core/appearance.dart';
import '../../widgets/common.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/country_picker.dart';
import '../../widgets/follow_button.dart';
import '../../widgets/logo.dart';
import '../../widgets/note_bubble.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/post_card.dart';
import '../../widgets/profile_about.dart';
import '../../widgets/report_sheet.dart';
import '../../widgets/rich_body.dart';
import '../../widgets/share_sheet.dart';
import '../../widgets/song_chip.dart';
import '../explore/explore_screen.dart';
import '../home/home_shell.dart';
import '../messages/chat_screen.dart';
import '../notes/note_sheets.dart';
import '../playlists/playlist_screens.dart';
import '../../trevix_stream/stream_studio_screen.dart';
import '../../trevix_stream/trevix_stream_config.dart';
import '../settings/settings_screen.dart';
import '../stories/story_viewer.dart';
import '../wallet/gifts_screen.dart';
import '../ads/ads_screen.dart';
import '../../widgets/ond_ad_chrome.dart';
import '../../widgets/ond_ad_meta.dart';
import 'drafts_view.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import 'profile_photo_viewer.dart';
import 'saved_view.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.username, this.asTab = false});

  final String username;
  final bool asTab;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Profile? _profile;
  Object? _error;
  String _tab = 'posts';
  final Map<String, Paged<dynamic>> _lists = {};
  final _scroll = ScrollController();
  final _postAds = OndAdBinding();
  bool _adultPrompted = false;
  bool _adultBlocked = false;

  @override
  void initState() {
    super.initState();
    _load();
    notesChanged.addListener(_load);
    postPinChanged.addListener(_onPinChanged);
    AdultConsent.instance.addListener(_onAdultConsent);
    if (widget.asTab) {
      tabReselect.addListener(_onReselect);
      postCreated.addListener(_onCreated);
    }
  }

  void _onAdultConsent() {
    if (!mounted) return;
    if (_adultBlocked && AdultConsent.instance.accepted(_profile?.user.id ?? 0)) {
      setState(() => _adultBlocked = false);
    } else {
      setState(() {});
    }
  }

  /// Al cambiar el nombre de usuario propio, la pestaña Perfil recibe el nuevo: las listas se rehacen con él.
  @override
  void didUpdateWidget(covariant ProfileScreen old) {
    super.didUpdateWidget(old);
    if (old.username.toLowerCase() == widget.username.toLowerCase()) return;
    for (final l in _lists.values) {
      l.dispose();
    }
    _lists.clear();
    _error = null;
    _load();
  }

  @override
  void dispose() {
    tabReselect.removeListener(_onReselect);
    postCreated.removeListener(_onCreated);
    notesChanged.removeListener(_load);
    postPinChanged.removeListener(_onPinChanged);
    AdultConsent.instance.removeListener(_onAdultConsent);
    final id = _profile?.user.id;
    if (id != null && songPlayer.currentKey == 'profile:$id') songPlayer.stop();
    _scroll.dispose();
    for (final l in _lists.values) {
      l.dispose();
    }
    super.dispose();
  }

  void _onReselect() {
    if (tabReselect.value == 4 && _scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
    }
  }

  void _onPinChanged() {
    final change = postPinChanged.value;
    if (change == null || change.$1 != _profile?.user.id) return;
    final list = _lists['posts'];
    if (list != null && list.loaded) list.refresh();
  }

  void _onCreated() {
    final post = postCreated.value;
    if (post == null) return;
    final key = post.isThread ? 'threads' : 'posts';
    final list = _lists[key];
    if (list != null && list.loaded) {
      final first = list.items.firstOrNull;
      if (key == 'posts' && first is Post && first.pinned) {
        list.items.insert(1, post);
        list.changed();
      } else {
        list.insert(post);
      }
    }
    if (post.media.isNotEmpty) _lists['media']?.insert(post);
    if (post.visibility == 'subscribers') _lists['exclusive']?.insert(post);
  }

  Future<void> _load() async {
    try {
      final res = await api.get('users/${Uri.encodeComponent(widget.username)}');
      if (!mounted) return;
      setState(() {
        _profile = Profile.fromJson(res.map);
        _error = null;
      });
      _maybeAdultGate();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Advertencia +18 / explícito una sola vez al entrar al perfil (por autor).
  void _maybeAdultGate() {
    final p = _profile;
    if (p == null || p.isOwn || _adultPrompted) return;
    if (!p.adultGate || AdultConsent.instance.accepted(p.user.id)) {
      _adultBlocked = false;
      return;
    }
    _adultPrompted = true;
    _adultBlocked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _profile?.user.id != p.user.id) return;
      final explicit = p.user.adultLabel == 'explicit';
      final ok = await confirm(
        context,
        explicit ? tr('Contenido explícito') : tr('Contenido para adulto'),
        explicit
            ? tr('Este perfil puede tener contenido explícito. Solo se te pedirá una vez. ¿Quieres seguir?')
            : tr('Este perfil tiene contenido +18. Solo se te pedirá una vez. ¿Quieres seguir?'),
        action: tr('Mirar'),
      );
      if (!mounted) return;
      if (ok) {
        await AdultConsent.instance.accept(p.user.id);
        setState(() => _adultBlocked = false);
      } else if (!widget.asTab && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        setState(() => _adultBlocked = true);
      }
    });
  }

  Future<void> _setUserAdult(Profile p, String? label) async {
    try {
      final res = await api.post('admin/users/${p.user.id}/adult', {'label': label ?? 'none'});
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      await _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _refresh() async {
    await _load();
    if (_tab == 'drafts' || (_tab == 'saved' && _savedKind == 'stories')) {
      storiesChanged.value++;
      return;
    }
    await _list(_listKey).refresh();
  }

  /// Guardado: categoría (saved | private | liked) y tipo (all | posts | reels | stories).
  String _savedCat = 'saved';
  String _savedKind = 'all';

  String get _listKey => _tab == 'saved' ? 'saved:$_savedCat:$_savedKind' : _tab;

  Paged<dynamic> _list(String key) => _lists.putIfAbsent(key, () {
        final u = Uri.encodeComponent(widget.username);
        if (key.startsWith('saved:')) {
          final parts = key.split(':');
          return Paged<dynamic>(savedPath(parts[1]), Post.fromJson, query: {'kind': parts[2]});
        }
        switch (key) {
          case 'music':
            return Paged<dynamic>('users/$u/music', Song.fromJson);
          case 'lists':
            return Paged<dynamic>('users/$u/playlists', Playlist.fromJson);
          default:
            if (key == 'posts' || key == 'exclusive') {
              late final Paged<Post> paged;
              paged = Paged<Post>(
                'users/$u/posts',
                Post.fromJson,
                query: {'tab': key},
                onMeta: (meta) => _postAds.onPagedMeta(paged, meta),
              );
              return paged;
            }
            return Paged<dynamic>('users/$u/posts', Post.fromJson, query: {'tab': key});
        }
      });

  /// Tras suscribirse: el perfil y las listas ya incluyen las publicaciones exclusivas.
  void _afterSubscribe() {
    setState(() {});
    _load();
    for (final l in _lists.values) {
      l.refresh();
    }
  }

  Map<String, (IconData, String)> _tabs(Profile p) => {
        'posts': (CupertinoIcons.square_grid_2x2, tr('Publicaciones')),
        if (p.collaborator != null && (p.isOwn || p.collaborator!.hasAccess)) 'exclusive': (CupertinoIcons.star_circle, tr('Exclusivas')),
        if (p.user.isCreator)
          'lists': (CupertinoIcons.list_bullet_below_rectangle, tr('Listas de reproducción'))
        else
          'threads': (CupertinoIcons.text_quote, tr('Hilos')),
        'media': (CupertinoIcons.photo_on_rectangle, tr('Multimedia')),
        if (p.user.isMusicArtist) 'music': (CupertinoIcons.music_note_2, tr('Música')),
        if (p.isOwn) 'saved': (CupertinoIcons.bookmark, tr('Guardado')),
        if (p.isOwn) 'drafts': (CupertinoIcons.tray, tr('Borradores')),
      };

  Future<void> _openStories(Profile p) async {
    try {
      final res = await api.get('users/${Uri.encodeComponent(p.user.username)}/stories');
      if (res.data is! Map || !mounted) return;
      final group = StoryGroup.fromJson(res.map);
      if (group.items.isEmpty) return;
      await pushFade(context, StoryViewer(groups: [group]));
      _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  bool _alertsBusy = false;

  /// La campana: avisos cuando esta cuenta publica, comparte una nota o sube una historia.
  Future<void> _toggleAlerts(Profile p) async {
    final on = !p.alerts;
    setState(() => _alertsBusy = true);
    try {
      final res = on ? await api.put('users/${p.user.id}/alerts', {}) : await api.delete('users/${p.user.id}/alerts');
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() => p.alerts = asBool(res.map['alerts']));
      toast(context, asStr(res.map['message'], tr('Listo.')));
    } catch (e) {
      if (mounted) toastError(context, e);
    } finally {
      if (mounted) setState(() => _alertsBusy = false);
    }
  }

  void _message(Profile p) {
    final reason = p.messageBlockedReason;
    if (p.conversationId == null && reason != null) {
      toast(context, reason, error: true);
      return;
    }
    push(context, ChatScreen(conversationId: p.conversationId, user: p.user));
  }

  Future<void> _toggleBlock(Profile p) async {
    final blocking = !p.isBlocked;
    if (blocking &&
        !await confirm(context, tr('Bloquear a @{username}', {'username': p.user.username}), tr('No podrá ver tu perfil ni escribirte, y dejarán de seguirse mutuamente.'),
            action: tr('Bloquear'), destructive: true)) {
      return;
    }
    try {
      final res = blocking ? await api.post('users/${p.user.id}/block') : await api.delete('users/${p.user.id}/block');
      if (mounted) toast(context, '${res.map['message'] ?? (blocking ? tr('Bloqueaste la cuenta.') : tr('Desbloqueaste la cuenta.'))}');
      _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _removeFollower(Profile p) async {
    if (!await confirm(context, tr('Quitar seguidor'), tr('@{username} dejará de seguirte. No se le notificará.', {'username': p.user.username}), action: tr('Quitar'), destructive: true)) return;
    try {
      final res = await api.delete('users/${p.user.id}/follower');
      if (mounted) toast(context, '${res.map['message'] ?? tr('Quitaste a este seguidor.')}');
      _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _warn(Profile p) async {
    final reason = await prompt(
      context,
      tr('Advertir a @{username}', {'username': p.user.username}),
      hint: tr('Motivo (lo verá la persona)'),
      action: tr('Advertir'),
      maxLength: 255,
      message: tr('Recibirá un aviso con el motivo y no podrá pedir el verificado durante 30 días. Quedará registrado en la auditoría.'),
    );
    if (reason == null || !mounted) return;
    try {
      final res = await api.post('admin/users/${p.user.id}/warn', {'reason': reason});
      if (mounted) toast(context, '${res.map['message'] ?? tr('Advertencia enviada.')}');
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _startLive() async {
    final me = context.read<AppState>().me?.user;
    if (me == null || !me.isStreamer) {
      toast(context, tr('Solo las cuentas Stream pueden emitir en vivo.'));
      return;
    }
    final stream = TrevixStreamConfig.of(context);
    final lk = LiveKitConfig.of(context);
    final ready = stream?.ready ?? lk?.ready ?? false;
    final anyMode = stream != null
        ? (stream.camera || stream.voiceChat || stream.obs)
        : (lk?.live ?? false);
    if (!ready || !anyMode) {
      toast(context, tr('El live no está disponible todavía.'));
      return;
    }
    await push(context, const StreamStudioScreen());
    if (mounted) _load();
  }

  Future<void> _joinLive(Profile p) async {
    final live = p.activeLive;
    if (live == null) return;
    try {
      await openLiveSession(context, live.id, title: live.title);
      if (mounted) _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  void _menu(Profile p) {
    final me = context.read<AppState>().me;
    final canWarn = !p.isOwn && me != null && me.isStaff && (me.isAdmin ? p.user.role != 'admin' : !p.user.isStaffRole);
    final canAdult = !p.isOwn && me != null && me.isStaff && (me.isAdmin || !p.user.isStaffRole);
    actionSheet(context, [
      SheetAction(tr('Compartir perfil'), CupertinoIcons.share, () => showShareSheet(
            context,
            url: p.webUrl,
            title: tr('{name} (@{username}) en TREVIX', {'name': p.user.displayName, 'username': p.user.username}),
            extra: [
              shareToChatAction(context,
                  url: p.webUrl, title: tr('{name} (@{username})', {'name': p.user.displayName, 'username': p.user.username})),
            ],
          )),
      SheetAction(tr('Copiar enlace'), CupertinoIcons.link, () {
        Clipboard.setData(ClipboardData(text: p.webUrl));
        toast(context, tr('Enlace copiado.'));
      }),
      if (!p.isOwn && (p.user.relation?.followsYou ?? false))
        SheetAction(tr('Quitar de mis seguidores'), CupertinoIcons.person_crop_circle_badge_minus, () => _removeFollower(p)),
      if (!p.isOwn)
        SheetAction(p.isBlocked ? tr('Desbloquear') : tr('Bloquear'), CupertinoIcons.nosign, () => _toggleBlock(p), destructive: !p.isBlocked),
      if (!p.isOwn) SheetAction(tr('Reportar cuenta'), CupertinoIcons.flag, () => showReportSheet(context, 'user', p.user.id), destructive: true),
      if (canWarn) SheetAction(tr('Advertir (equipo)'), CupertinoIcons.exclamationmark_triangle, () => _warn(p), destructive: true),
      if (canAdult) ...[
        SheetAction(tr('Marcar perfil +18'), CupertinoIcons.exclamationmark_shield, () => _setUserAdult(p, 'adult')),
        SheetAction(tr('Marcar contenido explícito'), CupertinoIcons.eye_slash, () => _setUserAdult(p, 'explicit')),
        if (p.user.isAdult)
          SheetAction(tr('Quitar marca +18 del perfil'), CupertinoIcons.checkmark_shield, () => _setUserAdult(p, null)),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    if (p == null) {
      return Scaffold(
        appBar: GlassBar(title: '@${widget.username}', showBack: !widget.asTab),
        body: _error != null
            ? (_error is ApiException && (_error as ApiException).status == 404
                ? NotFoundState(
                    title: tr('Esta cuenta no está disponible'),
                    message: tr('Puede que no exista o que no tengas acceso.'),
                    onBack: widget.asTab ? null : () => Navigator.of(context).maybePop(),
                  )
                : ErrorState(error: _error!, onRetry: () {
                    setState(() => _error = null);
                    _load();
                  }))
            : const Center(child: TrevixLogoDraw(size: 64)),
      );
    }
    final tabs = _tabs(p);
    if (!tabs.containsKey(_tab)) _tab = 'posts';
    final list = _list(_listKey);
    final locked = p.isBlocked || (!p.canView && !(p.collaborator?.hasAccess ?? false));
    final adultHold = _adultBlocked && !p.isOwn;
    final localList = _tab == 'drafts' || (_tab == 'saved' && _savedKind == 'stories');

    return Scaffold(
      body: Stack(children: [
        NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (!locked && !adultHold && !localList && n.metrics.extentAfter < 700) list.loadMore();
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            TxSliverRefresh(onRefresh: _refresh),
            SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_cover(p), _header(p)])),
            if (locked)
              SliverToBoxAdapter(
                child: p.isBlocked
                    ? EmptyState(
                        icon: CupertinoIcons.nosign,
                        title: tr('Bloqueaste esta cuenta'),
                        message: tr('No verás su contenido mientras esté bloqueada.'),
                        action: SoftButton(label: tr('Desbloquear'), onPressed: () => _toggleBlock(p)),
                      )
                    : EmptyState(
                        icon: CupertinoIcons.lock_fill,
                        title: tr('Esta cuenta es privada'),
                        message: tr('Síguela para ver sus publicaciones e historias.'),
                      ),
              )
            else if (adultHold)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: CupertinoIcons.exclamationmark_triangle_fill,
                  title: p.user.adultLabel == 'explicit' ? tr('Contenido explícito') : tr('Contenido para adulto'),
                  message: tr('Confirma que quieres ver este perfil. Solo se te pedirá una vez.'),
                  action: SoftButton(
                    label: tr('Mirar'),
                    onPressed: () async {
                      await AdultConsent.instance.accept(p.user.id);
                      if (mounted) setState(() => _adultBlocked = false);
                    },
                  ),
                ),
              )
            else ...[
              SliverPersistentHeader(delegate: _TabsHeader(tabs: tabs, selected: _tab, onSelect: (t) => setState(() => _tab = t))),
              if (_tab == 'saved')
                SliverToBoxAdapter(
                  child: SavedFilters(
                    category: _savedCat,
                    kind: _savedKind,
                    onChanged: (cat, kind) => setState(() {
                      _savedCat = cat;
                      _savedKind = kind;
                    }),
                  ),
                ),
              if (_tab == 'drafts')
                const DraftsSliver()
              else if (_tab == 'saved' && _savedKind == 'stories')
                const PrivateStoriesSliver()
              else
              ListenableBuilder(
                listenable: list,
                builder: (context, _) {
                  if (!list.loaded && !list.loading) Future.microtask(list.refresh);
                  if (_tab == 'lists') return PlaylistsSliver(paged: list, own: p.isOwn);
                  final grid = _tab == 'media' || (_tab == 'saved' && _savedKind == 'reels');
                  if (grid && list.items.isNotEmpty) {
                    final posts = list.items.cast<Post>().where((x) => x.media.isNotEmpty).toList();
                    return SliverPadding(
                      padding: const EdgeInsets.all(10),
                      sliver: SliverGrid(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 4, crossAxisSpacing: 4),
                        delegate: SliverChildBuilderDelegate((_, i) => MediaTile(post: posts[i]), childCount: posts.length),
                      ),
                    );
                  }
                  return PagedSliver<dynamic>(
                    paged: list,
                    skeleton: _tab != 'lists' && _tab != 'music',
                    empty: _tab == 'saved' ? _emptySaved() : _emptyFor(_tab, p),
                    itemBuilder: (context, item, i) {
                      if (item is Song) return SongTile(song: item, playKeyPrefix: 'profile');
                      final post = item as Post;
                      Widget card = Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 10 : 0),
                        child: PostCardFor(post: post, list: list, showPinned: _tab == 'posts'),
                      );
                      final labelAd = (_tab == 'posts' || _tab == 'exclusive') ? _postAds.labeledPost[post.id] : null;
                      if (labelAd != null) card = SponsoredPostChrome(ad: labelAd, child: card);
                      final ad = (_tab == 'posts' || _tab == 'exclusive') ? _postAds.afterPostId[post.id] : null;
                      if (ad == null) return card;
                      if (_postAds.skipStandaloneCard(ad)) return card;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          card,
                          SponsoredCard(
                            ad: ad,
                            postCard: (p) => PostCard(key: ValueKey('ad-post-${p.id}'), post: p),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ],
            const SliverPadding(padding: EdgeInsets.only(bottom: 120)),
          ],
        ),
      ),
        _topBar(p),
      ]),
    );
  }

  Widget _topBar(Profile p) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: ListenableBuilder(
        listenable: _scroll,
        builder: (context, _) {
          final offset = _scroll.hasClients ? _scroll.offset : 0.0;
          final t = ((offset - 120) / 60).clamp(0.0, 1.0).toDouble();
          return Container(
            decoration: BoxDecoration(
              color: Tx.bg.withAlpha((t * 235).round()),
              border: Border(bottom: BorderSide(color: Tx.border.withAlpha((t * 18).round()))),
            ),
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 96),
                      child: Opacity(
                        opacity: t,
                        child: EmojiText(
                          p.user.displayName,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tx.display(17),
                        ),
                      ),
                    ),
                    Row(children: [
                      const SizedBox(width: 10),
                      if (!widget.asTab) _CircleIcon(icon: CupertinoIcons.chevron_back, onTap: () => Navigator.of(context).maybePop()),
                      const Spacer(),
                      if (p.isOwn) ...[
                        if ((LiveKitConfig.of(context)?.live ?? false) && context.read<AppState>().me!.user.isStreamer)
                          _CircleIcon(icon: CupertinoIcons.dot_radiowaves_left_right, onTap: _startLive, live: true),
                        _CircleIcon(icon: CupertinoIcons.gear_alt, onTap: () => push(context, const SettingsScreen())),
                        const SizedBox(width: 8),
                      ],
                      _CircleIcon(icon: CupertinoIcons.ellipsis, onTap: () => _menu(p)),
                      const SizedBox(width: 10),
                    ]),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _emptySaved() => switch (_savedCat) {
        'private' => EmptyState(
            icon: CupertinoIcons.lock,
            title: tr('Nada en Solo yo'),
            message: tr('Las publicaciones y reels que publiques con la visibilidad «Solo yo» aparecerán aquí. Nadie más los ve.'),
          ),
        'liked' => EmptyState(
            icon: CupertinoIcons.heart,
            title: tr('Aún no te gusta nada'),
            message: tr('Las publicaciones y reels a los que les des me gusta aparecerán aquí. Solo tú ves esta lista.'),
          ),
        _ => EmptyState(icon: CupertinoIcons.bookmark, title: tr('Nada guardado'), message: tr('Guarda publicaciones para verlas después. Solo tú ves esta lista.')),
      };

  Widget _emptyFor(String tab, Profile p) {
    final own = p.isOwn;
    return switch (tab) {
      'exclusive' => EmptyState(
          icon: CupertinoIcons.star_circle,
          title: tr('Sin publicaciones exclusivas'),
          message: own ? tr('Al publicar, elige «Suscriptores» en ¿Quién puede verla?') : tr('Todavía no ha publicado contenido exclusivo.'),
        ),
      'threads' => EmptyState(icon: CupertinoIcons.text_quote, title: tr('Sin hilos'), message: own ? tr('Comparte una idea larga con un hilo.') : tr('Todavía no ha publicado hilos.')),
      'media' => EmptyState(icon: CupertinoIcons.photo_on_rectangle, title: tr('Sin fotos ni videos'), message: own ? tr('Tus fotos y videos aparecerán aquí.') : null),
      'music' => EmptyState(icon: CupertinoIcons.music_note_list, title: tr('Sin canciones publicadas')),
      'saved' => EmptyState(icon: CupertinoIcons.bookmark, title: tr('Nada guardado'), message: tr('Guarda publicaciones para verlas después. Solo tú ves esta lista.')),
      _ => EmptyState(icon: CupertinoIcons.square_pencil, title: tr('Sin publicaciones'), message: own ? tr('Comparte tu primera publicación.') : tr('Todavía no ha publicado nada.')),
    };
  }

  List<ProfilePhotoPage> _photoPages(Profile p) {
    final pages = <ProfilePhotoPage>[];
    if (p.user.coverUrl != null) {
      pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.cover, url: p.user.coverUrl!, label: tr('Foto de portada')));
    }
    if (p.user.avatarUrl != null) {
      pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.avatar, url: p.user.avatarUrl!, label: tr('Foto de perfil')));
    }
    final media = _lists['media'];
    if (media != null) {
      for (final item in media.items) {
        if (item is! Post) continue;
        for (final m in item.media) {
          if (m.type == 'image') {
            pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.gallery, url: m.url, publishedAt: item.createdAt));
          }
        }
      }
    }
    return pages;
  }

  void _openPhotos(Profile p, ProfilePhotoKind kind) {
    final pages = _photoPages(p);
    if (pages.isEmpty) return;
    final index = pages.indexWhere((e) => e.kind == kind).clamp(0, pages.length - 1);
    openProfilePhotos(
      context,
      user: p.user,
      pages: pages,
      initialIndex: index < 0 ? 0 : index,
      isOwn: p.isOwn,
      alerts: p.alerts,
      onAlertsToggle: p.isOwn ? null : () => _toggleAlerts(p),
      onProfileChanged: _load,
    );
  }

  Widget _cover(Profile p) {
    final top = MediaQuery.of(context).padding.top;
    final live = p.activeLive;
    return SizedBox(
      height: 150 + top,
      child: Stack(fit: StackFit.expand, children: [
        if (p.user.coverUrl != null)
          GestureDetector(
            onTap: live != null ? () => _joinLive(p) : () => _openPhotos(p, ProfilePhotoKind.cover),
            child: NetImage(p.user.coverUrl, fit: BoxFit.cover),
          )
        else
          GestureDetector(
            onTap: live != null ? () => _joinLive(p) : null,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Tx.purple700, Tx.blue, Color(0xFF0E7490)]),
              ),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withAlpha(110), Colors.transparent, Tx.bg.withAlpha(200)],
              stops: const [0, .45, 1],
            ),
          ),
        ),
        if (live != null)
          Positioned(
            right: 16,
            bottom: 28,
            child: GestureDetector(
              onTap: () => _joinLive(p),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFE11D48),
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: [BoxShadow(color: Colors.black.withAlpha(80), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(CupertinoIcons.dot_radiowaves_left_right, size: 14, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    p.isOwn ? tr('Estás en vivo') : tr('EN VIVO'),
                    style: Tx.body(12.5, weight: FontWeight.w800, color: Colors.white),
                  ),
                ]),
              ),
            ),
          ),
        if (!p.isBlocked && (p.note != null || p.isOwn))
          Positioned(
            left: 22,
            bottom: 27,
            child: NoteCloud(
              text: p.note?.label ?? tr('Publicar una nota'),
              sticker: p.note?.sticker,
              placeholder: p.note == null,
              maxWidth: 170,
              fontSize: 12.5,
              maxLines: 3,
              onTap: () => p.note != null ? openNote(context, p.note!) : composeNote(context),
            ),
          ),
      ]),
    );
  }

  Widget _header(Profile p) {
    final u = p.user;
    final d = p.details;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Transform.translate(
            offset: const Offset(0, -30),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Tx.bg, width: 4),
                boxShadow: p.activeLive != null
                    ? [BoxShadow(color: const Color(0xFFE11D48).withAlpha(160), blurRadius: 14, offset: Offset.zero)]
                    : null,
              ),
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                Avatar(
                  user: u,
                  size: 92,
                  liveRing: p.activeLive != null,
                  ring: p.activeLive == null && p.storiesActive,
                  ringSeen: p.activeLive == null && p.storiesActive && !p.storiesUnseen,
                  online: u.online && !p.isOwn && p.activeLive == null,
                  onTap: p.activeLive != null
                      ? () => _joinLive(p)
                      : (p.storiesActive
                          ? () => _openStories(p)
                          : (p.user.avatarUrl != null ? () => _openPhotos(p, ProfilePhotoKind.avatar) : null)),
                ),
                if (p.activeLive != null)
                  Positioned(
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFE11D48), borderRadius: BorderRadius.circular(99)),
                      child: Text(tr('EN VIVO'), style: Tx.body(10, weight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          // El avatar sube 30 px sobre la portada y el nombre sube 18: los botones quedan a la altura visible del
          // avatar para no montarse sobre el nombre.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 34),
              child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (p.isOwn) ...[
                    SoftButton(
                      label: tr('Editar perfil'),
                      icon: CupertinoIcons.pencil,
                      onPressed: () async {
                        await push(context, const EditProfileScreen());
                        _load();
                      },
                    ),
                  ] else if (!p.isBlocked) ...[
                    if (p.canView || p.conversationId != null)
                      _RoundAction(icon: CupertinoIcons.chat_bubble_text, label: tr('Mensaje'), onTap: () => _message(p)),
                    if (p.canView)
                      _RoundAction(
                        icon: p.alerts ? CupertinoIcons.bell_fill : CupertinoIcons.bell,
                        label: p.alerts ? tr('Desactivar avisos de sus publicaciones') : tr('Avisarme cuando publique, comparta una nota o suba una historia'),
                        active: p.alerts,
                        onTap: _alertsBusy ? null : () => _toggleAlerts(p),
                      ),
                    _RoundAction(icon: CupertinoIcons.gift, label: tr('Enviar un regalo'), onTap: () => sendGift(context, u)),
                    FollowButton(user: u, height: 40, onChanged: _load),
                  ],
                ]),
              ),
            ),
            ),
          ),
        ]),
        Transform.translate(
          offset: const Offset(0, -18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: EmojiText(u.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(24))),
              if (u.isVerified) ...[const SizedBox(width: 6), const VerifiedBadge(size: 21)],
            ]),
            const SizedBox(height: 2),
            Row(children: [
              Text('@${u.username}', style: Tx.body(14.5, color: Tx.muted)),
              if (u.relation?.followsYou == true && !p.isOwn) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(6)),
                  child: Text(tr('Te sigue'), style: Tx.body(11.5, weight: FontWeight.w600, color: Tx.muted)),
                ),
              ],
              if (u.isPrivate) ...[const SizedBox(width: 8), Icon(CupertinoIcons.lock_fill, size: 13, color: Tx.subtle)],
            ]),
            if (u.creatorLabel != null || u.isStaffRole) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (u.creatorLabel != null)
                  _Badge(icon: u.isMusicArtist ? CupertinoIcons.music_mic : CupertinoIcons.star_fill, label: u.creatorLabel!, gradient: true),
                if (u.role == 'admin') _Badge(icon: CupertinoIcons.shield_fill, label: tr('Administrador')),
                if (u.role == 'moderator') _Badge(icon: CupertinoIcons.shield_lefthalf_fill, label: tr('Moderador')),
              ]),
            ],
            if (u.bio.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              RichBody(u.bio.trim(), style: Tx.body(15, height: 1.45)),
            ],
            if (d?.song != null && d!.song!.available) ...[
              const SizedBox(height: 12),
              ProfileSongPill(song: d.song!, playKey: 'profile:${u.id}'),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 6, children: [
              if (d?.city != null) _Meta(icon: CupertinoIcons.house, text: tr('Vive en {city}', {'city': d!.city})),
              if (d?.hometown != null) _Meta(icon: CupertinoIcons.location, text: tr('De {hometown}', {'hometown': d!.hometown})),
              for (final l in d?.links.take(2) ?? const <ProfileLink>[])
                GestureDetector(
                  onTap: () => openUrl(context, l.url),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(CupertinoIcons.link, size: 14, color: Tx.accent),
                    const SizedBox(width: 4),
                    Text(l.title, style: Tx.body(13.5, color: Tx.accent)),
                  ]),
                ),
              if (u.website != null)
                GestureDetector(
                  onTap: () => openUrl(context, u.website!),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 72),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(CupertinoIcons.link, size: 14, color: Tx.accent),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          prettyUrl(u.website!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tx.body(13.5, color: Tx.accent),
                        ),
                      ),
                    ]),
                  ),
                ),
              if (u.country != null)
                _Meta(icon: CupertinoIcons.location, text: '${countryFlag(u.country!)} ${context.read<AppState>().countryName(u.country!)}'.trim()),
              if (u.createdAt != null) _Meta(icon: CupertinoIcons.calendar, text: tr('Se unió en {date}', {'date': monthYear(u.createdAt)})),
              if (d != null && (d.hasAbout || d.interests.isNotEmpty || d.links.length > 2))
                GestureDetector(
                  onTap: () => showProfileAbout(context, u, d),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(CupertinoIcons.info_circle, size: 14, color: Tx.accent),
                    const SizedBox(width: 4),
                    Text(tr('Información'), style: Tx.body(13.5, weight: FontWeight.w600, color: Tx.accent)),
                  ]),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              _Stat(value: u.postsCount, label: tr('publicaciones')),
              _Stat(
                value: u.followersCount,
                label: u.followersCount == 1 ? tr('seguidor') : tr('seguidores'),
                onTap: p.canView ? () => push(context, FollowListScreen(username: u.username, followers: true)) : null,
              ),
              _Stat(
                value: u.followingCount,
                label: tr('siguiendo'),
                onTap: p.canView ? () => push(context, FollowListScreen(username: u.username, followers: false)) : null,
              ),
            ]),
            if (CollaboratorCard.visibleFor(p)) CollaboratorCard(profile: p, onChanged: _afterSubscribe),
          ]),
        ),
      ]),
    );
  }
}

/// Tarjeta de publicación conectada a una lista mixta del perfil.
class PostCardFor extends StatelessWidget {
  const PostCardFor({super.key, required this.post, required this.list, this.showPinned = false});

  final Post post;
  final Paged<dynamic> list;
  final bool showPinned;

  @override
  Widget build(BuildContext context) {
    return PostCard(
      key: ValueKey('profile-post-${post.id}'),
      post: post,
      showPinned: showPinned,
      onRemoved: () => list.remove((x) => x is Post && x.id == post.id),
      onReplaced: (p) {
        final i = list.items.indexWhere((x) => x is Post && x.id == post.id);
        if (i >= 0) {
          list.items[i] = p;
          list.changed();
        }
      },
    );
  }
}

/// Pestañas del perfil como iconos (el nombre va en la descripción accesible y en el texto de ayuda).
class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader({required this.tabs, required this.selected, required this.onSelect});

  final Map<String, (IconData, String)> tabs;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: BoxDecoration(color: Tx.bg, border: Border(bottom: BorderSide(color: Tx.border))),
      child: Row(children: [
        for (final e in tabs.entries)
          Expanded(
            child: Tooltip(
              message: e.value.$2,
              child: Semantics(
                button: true,
                selected: selected == e.key,
                label: e.value.$2,
                child: InkWell(
                  onTap: () => onSelect(e.key),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: selected == e.key ? Tx.text : Colors.transparent, width: 2)),
                    ),
                    child: Icon(e.value.$1, size: 23, color: selected == e.key ? Tx.text : Tx.subtle),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  @override
  bool shouldRebuild(covariant _TabsHeader old) => old.selected != selected || old.tabs.length != tabs.length;
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon({required this.icon, required this.onTap, this.live = false});

  final IconData icon;
  final VoidCallback onTap;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final onCover = !Tx.isDark;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Ink(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onCover ? Colors.white.withAlpha(235) : Colors.black.withAlpha(155),
              border: Border.all(
                color: live ? const Color(0xFFE11D48).withAlpha(200) : (onCover ? Colors.black.withAlpha(18) : Colors.white.withAlpha(40)),
                width: live ? 1.5 : 1,
              ),
              boxShadow: [
                BoxShadow(color: Colors.black.withAlpha(onCover ? 28 : 60), blurRadius: 10, offset: const Offset(0, 3)),
              ],
            ),
            child: Icon(
              icon,
              color: live ? const Color(0xFFE11D48) : (onCover ? Tx.text : Colors.white),
              size: 18,
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón redondo solo con icono junto a «Seguir» (mensaje, campana y regalo); [label] es su descripción accesible.
class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, this.onTap, this.active = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          toggled: active ? true : null,
          child: Material(
            color: active ? Tx.alpha(Tx.purple500, .18) : Tx.surface3,
            shape: CircleBorder(side: BorderSide(color: active ? Tx.alpha(Tx.purple500, .6) : Tx.borderStrong)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 19, color: active ? Tx.accent : Tx.text)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, this.gradient = false});

  final IconData icon;
  final String label;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: gradient ? Tx.brandSoft : null,
        color: gradient ? null : Tx.surface3,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: gradient ? Tx.alpha(Tx.purple500, .4) : Tx.borderStrong),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: gradient ? Tx.accent : Tx.muted),
        const SizedBox(width: 5),
        gradient
            ? GradientText(label, style: Tx.body(12.5, weight: FontWeight.w700))
            : Text(label, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted)),
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: Tx.subtle),
      const SizedBox(width: 4),
      Text(text, style: Tx.body(13.5, color: Tx.muted)),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.onTap});

  final int value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final liquid = Appearance.instance.liquidGlass;
    final box = Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: liquid ? Colors.transparent : Tx.surface1,
        borderRadius: BorderRadius.circular(16),
        border: liquid ? null : Border.all(color: Tx.border),
      ),
      child: Column(children: [
        Text(compact(value), style: Tx.display(19)),
        const SizedBox(height: 2),
        Text(label, style: Tx.body(12, color: Tx.onGlassMuted)),
      ]),
    );
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: liquid
              ? LiquidGlassPress(enabled: onTap != null, compress: true, child: LiquidGlass(borderRadius: BorderRadius.circular(16), child: box))
              : box,
        ),
      ),
    );
  }
}
