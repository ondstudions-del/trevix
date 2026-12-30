import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/background.dart';
import '../../core/catalog.dart';
import '../../core/feed_cache.dart';
import '../../core/network.dart';
import '../../core/events.dart';
import '../../core/haptics.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/upload_progress.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/logo.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/feed_follow_suggestions.dart';
import '../../widgets/feed_recommended_rail.dart';
import '../../widgets/group_invite_card.dart';
import '../../widgets/link_preview.dart';
import '../../widgets/media.dart';
import '../../widgets/post_card.dart';
import '../../widgets/youtube_card.dart';
import '../../widgets/skeleton.dart';
import '../ads/ads_screen.dart';
import '../../widgets/ond_ad_chrome.dart';
import '../../widgets/ond_ad_meta.dart';
import '../home/home_shell.dart';
import '../explore/search_screen.dart';
import '../messages/inbox_screen.dart';
import '../reels/reels_screen.dart';
import '../stories/stories_bar.dart';

/// Barras superior e inferior del inicio ocultas mientras se baja por el feed.
final feedChromeHidden = ValueNotifier<bool>(false);

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> with WidgetsBindingObserver {
  String _tab = 'foryou';
  final Map<String, Paged<Post>> _feeds = {};
  final _scroll = ScrollController();
  final _stories = StoriesController();
  bool _dismissedNotice = false;

  /// Anuncios de ODA-DS (meta.sponsored): van después de la publicación ancla; las promocionadas llevan etiqueta en la lista.
  final Map<String, OndAdBinding> _ondAds = {};

  /// Primera publicación de «Sugerencias para ti» (cuando se acaba la pestaña, el feed sigue con todo lo demás).
  final Map<String, int> _suggestedFrom = {};

  /// Publicaciones con id mayor al máximo del feed cargado (GET feed/newer cada 30 s y al volver a la app).
  int _newer = 0;
  bool _loadingNewer = false;
  Timer? _newerTimer;

  Paged<Post> get _feed => _feeds.putIfAbsent(_tab, () {
        final tab = _tab;
        final userId = context.read<AppState>().me?.id ?? 0;
        late final Paged<Post> paged;
        paged = Paged<Post>(
          'feed',
          Post.fromJson,
          query: {'tab': tab},
          reshuffleOnRefresh: tab == 'foryou',
          smooth: true,
          keepCached: () => mounted && tab == _tab && _scroll.hasClients && _scroll.offset > 160,
          onMeta: (meta) => _onMeta(tab, paged, meta),
          onFirstPage: userId > 0 ? (raw) => unawaited(FeedCache.save(userId, tab, raw)) : null,
        );
        paged.addListener(() => _onFeedChanged(tab, paged));
        if (userId > 0) {
          unawaited(FeedCache.load(userId, tab).then((raw) {
            if (raw == null || !mounted) return;
            try {
              paged.seed(raw);
              if (paged.fromCache) launchSkeleton.value = false;
            } catch (_) {}
          }));
        }
        return paged;
      });

  void _onFeedChanged(String tab, Paged<Post> paged) {
    if (!mounted || tab != _tab) return;
    if (paged.hasHeld && _newer < paged.heldCount && !_loadingNewer) {
      _heldTab = tab;
      setState(() => _newer = paged.heldCount.clamp(1, 99));
    } else if (!paged.hasHeld && _heldTab == tab) {
      _heldTab = null;
      _clearNewerBadge();
    }
    if (paged.items.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && tab == _tab) _prefetchAhead(paged, _builtUpTo[tab] ?? 0);
    });
  }

  String? _heldTab;
  final Map<String, int> _builtUpTo = {};
  final Set<int> _prefetchedPosts = {};

  /// Prepara imágenes y enlaces de las publicaciones que vienen.
  void _prefetchAhead(Paged<Post> paged, int from) {
    final saver = DataSaver.instance.active;
    final items = paged.items;
    final end = (from + (saver ? 2 : 6)).clamp(0, items.length);
    if (_prefetchedPosts.length > 500) _prefetchedPosts.clear();
    for (var i = from; i < end; i++) {
      final post = items[i];
      if (!_prefetchedPosts.add(post.id) || post.locked || post.spoiler || post.adultGate || post.isAdult) continue;
      final source = post.media.isNotEmpty ? post : post.shared;
      if (source != null && !source.locked && !source.adultGate && !source.isAdult) {
        for (final m in source.media.take(saver ? 1 : 2)) {
          MediaGallery.prefetch(context, m);
        }
      }
      final group = post.shared == null ? GroupInviteCard.extractCode(post.body) : null;
      if (group != null) {
        unawaited(GroupInviteCard.load(group));
      } else if (post.media.isEmpty && post.shared == null && YouTubeCard.extractId(post.body) == null) {
        final link = LinkPreviewCard.firstUrl(post.body);
        if (link != null) unawaited(LinkPreviewCard.load(link));
      }
    }
  }

  void _onMeta(String tab, Paged<Post> paged, Map<String, dynamic> meta) {
    final page = paged.items.sublist(paged.pageStart.clamp(0, paged.items.length));
    if (paged.pageStart == 0) {
      _ondAds.remove(tab);
      _suggestedFrom.remove(tab);
      if (tab == _tab) _clearNewerBadge();
    }
    if (page.isEmpty) return;
    if (asBool(meta['suggested']) && !_suggestedFrom.containsKey(tab)) _suggestedFrom[tab] = page.first.id;
    _ondAds.putIfAbsent(tab, () => OndAdBinding()).onPagedMeta(paged, meta);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    tabReselect.addListener(_onReselect);
    postCreated.addListener(_onCreated);
    storiesChanged.addListener(_stories.load);
    notesChanged.addListener(_stories.load);
    _stories.load();
    startLaunchSkeleton();
    unawaited(FeedFollowSuggestions.preload());
    final pace = PollPace();
    _newerTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && pace.due(context, push: BackgroundNotices.instant)) _checkNewer();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _newerTimer?.cancel();
    _chromeIdle?.cancel();
    feedChromeHidden.value = false;
    tabReselect.removeListener(_onReselect);
    postCreated.removeListener(_onCreated);
    storiesChanged.removeListener(_stories.load);
    notesChanged.removeListener(_stories.load);
    _scroll.dispose();
    _stories.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkNewer();
  }

  void _clearNewerBadge() {
    if (mounted) setState(() => _newer = 0);
  }

  int? _maxLoadedPostId(Iterable<Post> items) {
    var maxId = 0;
    for (final p in items) {
      if (p.id > maxId) maxId = p.id;
    }
    return maxId > 0 ? maxId : null;
  }

  String? _loadedIdsParam(Iterable<int> ids) {
    final list = ids.toList();
    if (list.isEmpty) return null;
    if (list.length > 800) list.removeRange(800, list.length);
    return list.join(',');
  }

  Map<String, dynamic>? _newerQuery(String tab, Paged<Post> feed, {bool includePosts = false}) {
    final after = _maxLoadedPostId(feed.items);
    if (after == null) return null;
    return {
      'tab': tab,
      'after': after,
      'include': includePosts ? '1' : '0',
      if (_loadedIdsParam(feed.items.map((p) => p.id)) case final loaded?) 'loaded': loaded,
    };
  }

  int _newerCountFromResponse(ApiResponse res) {
    final fromData = res.map['count'];
    if (fromData is int) return fromData;
    if (fromData is num) return fromData.toInt();
    final fromMeta = res.meta['count'];
    if (fromMeta is int) return fromMeta;
    if (fromMeta is num) return fromMeta.toInt();
    return res.list.length;
  }

  Future<void> _checkNewer() async {
    final feed = _feed;
    if (!mounted || _tab == 'trending' || !feed.loaded || feed.loading || feed.hasHeld) return;
    if (feed.items.isEmpty) {
      _clearNewerBadge();
      return;
    }
    final tab = _tab;
    final query = _newerQuery(tab, feed);
    if (query == null) return;
    try {
      final res = await api.get('feed/newer', query);
      final count = _newerCountFromResponse(res);
      if (mounted && tab == _tab) setState(() => _newer = count.clamp(0, 99));
    } catch (_) {
      // Sin conexión: se vuelve a intentar en el siguiente ciclo.
    }
  }

  Future<void> _showNewer() async {
    if (_loadingNewer) return;
    final feed = _feed;
    final tab = _tab;
    final seen = feed.items.map((p) => p.id).toSet();
    setState(() {
      _newer = 0;
      _loadingNewer = true;
    });
    if (_scroll.hasClients) {
      await _scroll.animateTo(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
    if (feed.hasHeld) {
      _builtUpTo[tab] = 0;
      feed.showHeld();
      if (mounted) setState(() => _loadingNewer = false);
      return;
    }
    try {
      var prepended = false;
      final query = _newerQuery(tab, feed, includePosts: true);
      if (query != null) {
        try {
          final res = await api.get('feed/newer', query);
          final incoming = res.list.map(Post.fromJson).where((p) => !seen.contains(p.id)).toList();
          if (incoming.isNotEmpty) {
            for (final post in incoming.reversed) {
              feed.insert(post);
            }
            prepended = true;
            _clearNewerBadge();
          } else if (mounted) {
            _clearNewerBadge();
          }
        } catch (_) {}
      }
      if (!prepended) await feed.refresh();
    } finally {
      if (mounted) setState(() => _loadingNewer = false);
    }
  }

  void _onReselect() {
    if (tabReselect.value != 0 || !_scroll.hasClients) return;
    if (_scroll.offset > 10) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    } else {
      _feed.refresh();
      _stories.load();
    }
  }

  Future<void> _refreshHeader() async {
    await _stories.load();
  }

  Widget Function(BuildContext, Post, int) _itemBuilder(Paged<Post> feed) {
    final base = postBuilder(feed);
    final tab = _tab;
    return (context, post, i) {
      _builtUpTo[tab] = i;
      _prefetchAhead(feed, i + 1);
      var card = base(context, post, i);
      final binding = _ondAds[tab];
      final labelAd = binding?.labeledPost[post.id];
      if (labelAd != null) card = SponsoredPostChrome(ad: labelAd, child: card);
      final afterAd = binding?.afterPostId[post.id];
      final suggested = _suggestedFrom[tab] == post.id;
      final people = tab == 'foryou' && i > 0 && (i + 1) % 6 == 0;
      // Estructura fija: si la publicación cambia de posición, su tarjeta conserva el estado.
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (suggested) const _SuggestedDivider(),
        KeyedSubtree(key: ValueKey('feed-card-${post.id}'), child: card),
        if (people) FeedFollowSuggestions(slot: (i + 1) ~/ 6),
        if (afterAd != null && !binding!.skipStandaloneCard(afterAd))
          SponsoredCard(
            key: ValueKey('ad-${afterAd['id']}-${post.id}'),
            ad: afterAd,
            postCard: (p) => PostCard(key: ValueKey('ad-post-${p.id}'), post: p),
          ),
      ]);
    };
  }

  void _onCreated() {
    final post = postCreated.value;
    if (post == null || post.community != null) return;
    for (final entry in _feeds.entries) {
      if (entry.key != 'trending' && entry.value.loaded && !entry.value.items.any((p) => p.id == post.id)) {
        entry.value.insert(post);
      }
    }
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
  }

  Future<void> _resendVerification() async {
    try {
      final res = await api.post('me/email/verification');
      if (mounted) toast(context, '${res.map['message'] ?? tr('Te enviamos un nuevo enlace de verificación.')}');
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.select<AppState, Me?>((s) => s.me)!;
    final msgCount = context.select<AppState, int>((s) => s.counts.messages);
    final announcement = context.select<AppState, String>((s) => s.announcement);
    final feed = _feed;
    final bar = GlassBar(
      showBack: false,
      transparent: Appearance.instance.liquidGlass,
      leading: const Padding(padding: EdgeInsets.only(left: 16, right: 8), child: Wordmark(size: 30, gradientText: true)),
      actions: [
        LiquidGlassAppear(child: IconBadgeButton(glyph: TxGlyph.reels, liquidGlass: true, onTap: () => openReels(context))),
        LiquidGlassAppear(
          delay: 50,
          child: Semantics(
            label: tr('Buscar personas, grupos o comunidades'),
            button: true,
            child: IconBadgeButton(glyph: TxGlyph.search, liquidGlass: true, onTap: () => push(context, const SearchScreen())),
          ),
        ),
        LiquidGlassAppear(
          delay: 100,
          child: IconBadgeButton(
            glyph: TxGlyph.send,
            liquidGlass: true,
            count: msgCount,
            onTap: () => push(context, const InboxScreen()),
          ),
        ),
      ],
    );
    final topPad = MediaQuery.paddingOf(context).top;
    // Con vidrio líquido, solo los botones son gotas de cristal. Sin él, el menú conserva su diseño original.
    final header = Appearance.instance.liquidGlass
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Tx.alpha(Tx.bg, .72), Tx.alpha(Tx.bg, .3), Tx.alpha(Tx.bg, 0)],
                  stops: const [0, .7, 1],
                ),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(height: topPad),
                MediaQuery.removePadding(context: context, removeTop: true, child: LiquidGlassGroup(child: bar)),
              ]),
            ),
          )
        : Column(mainAxisSize: MainAxisSize.min, children: [
            Container(height: topPad, color: Tx.bg),
            MediaQuery.removePadding(context: context, removeTop: true, child: bar),
          ]);
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: NotificationListener<ScrollNotification>(
              onNotification: _onFeedScroll,
              child: _feedBody(feed, me, announcement, topPad),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<bool>(
            valueListenable: feedChromeHidden,
            builder: (context, hidden, child) => AnimatedSlide(
              offset: hidden ? const Offset(0, -1.05) : Offset.zero,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: child,
            ),
            child: header,
          ),
        ),
      ]),
    );
  }

  Timer? _chromeIdle;

  void _setChromeHidden(bool hidden) {
    if (feedChromeHidden.value != hidden) feedChromeHidden.value = hidden;
  }

  /// Al bajar se ocultan las barras; al subir, cerca del inicio o tras 2 s quieto vuelven.
  bool _onFeedScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification) {
      final d = n.scrollDelta ?? 0;
      if (n.metrics.pixels < 140) {
        _setChromeHidden(false);
      } else if (d > 4) {
        _setChromeHidden(true);
      } else if (d < -4) {
        _setChromeHidden(false);
      }
      _chromeIdle?.cancel();
      _chromeIdle = Timer(const Duration(seconds: 2), () => _setChromeHidden(false));
    }
    return false;
  }

  Widget _feedBody(Paged<Post> feed, Me me, String announcement, double topPad) {
    return Stack(children: [
        ListenableBuilder(
          listenable: Listenable.merge([launchSkeleton, Appearance.instance]),
          builder: (context, _) => PagedView<Post>(
            paged: feed,
            controller: _scroll,
            forceSkeleton: launchSkeleton.value,
            onRefresh: _refreshHeader,
            topInset: topPad + 52,
            prefetchScreens: 3,
            cacheExtent: 1200,
            itemBuilder: _itemBuilder(feed),
            header: [
              SliverToBoxAdapter(child: UploadProgressList(userId: me.user.id)),
              SliverToBoxAdapter(child: StoriesBar(controller: _stories)),
              FeedRecommendedRail(
                enabled: _tab == 'foryou' && !Appearance.instance.hideCommunityFeed,
                skeleton: launchSkeleton.value,
              ),
              if (!_dismissedNotice && announcement.isNotEmpty)
                SliverToBoxAdapter(
                  child: _Notice(
                    icon: CupertinoIcons.speaker_2_fill,
                    text: announcement,
                    onClose: () => setState(() => _dismissedNotice = true),
                  ),
                ),
              if (!me.emailVerified)
                SliverToBoxAdapter(
                  child: _Notice(
                    icon: CupertinoIcons.mail,
                    text: tr('Confirma tu correo ({email}) para publicar música y usar todas las funciones.', {'email': me.email}),
                    actionLabel: tr('Reenviar enlace'),
                    onAction: _resendVerification,
                  ),
                ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 54,
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (launchSkeleton.value)
                          const Row(children: [
                            _TabBone(width: 78),
                            SizedBox(width: 8),
                            _TabBone(width: 92),
                            SizedBox(width: 8),
                            _TabBone(width: 96),
                          ])
                        else
                          for (final (i, e) in feedTabs.entries.indexed)
                            Padding(
                              padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                              child: _FeedTabChip(
                                label: tr(e.value),
                                selected: _tab == e.key,
                                onTap: () {
                                  TxHaptic.tap();
                                  setState(() {
                                    _tab = e.key;
                                    _newer = _feeds[e.key]?.heldCount ?? 0;
                                  });
                                },
                              ),
                            ),
                      ]),
                    ),
                  ),
                ),
              ),
            ],
            empty: EmptyState(
              glyph: _tab == 'following' ? TxGlyph.users : TxGlyph.sparkles,
              title: switch (_tab) {
                'following' => tr('Aún no sigues a nadie'),
                'trending' => tr('Nada en tendencia por ahora'),
                _ => tr('Tu inicio está listo'),
              },
              message: switch (_tab) {
                'following' => tr('Sigue a personas desde Explorar y verás aquí lo que publican.'),
                'trending' => tr('Vuelve más tarde para ver lo más popular.'),
                _ => tr('Publica algo o explora para descubrir personas.'),
              },
            ),
          ),
        ),
        if (feed.items.isNotEmpty && (_newer > 0 || _loadingNewer))
          ValueListenableBuilder<bool>(
            valueListenable: feedChromeHidden,
            builder: (context, hidden, child) => AnimatedPositioned(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              top: topPad + (hidden ? 10 : 62),
              left: 0,
              right: 0,
              child: child!,
            ),
            child: Center(
              child: _NewPostsPill(
                count: _newer,
                loading: _loadingNewer,
                onTap: _showNewer,
              ),
            ),
          ),
    ]);
  }
}

/// «N publicaciones nuevas»: sube al inicio y carga lo nuevo.
class _NewPostsPill extends StatefulWidget {
  const _NewPostsPill({required this.count, required this.onTap, this.loading = false});

  final int count;
  final VoidCallback onTap;
  final bool loading;

  @override
  State<_NewPostsPill> createState() => _NewPostsPillState();
}

class _NewPostsPillState extends State<_NewPostsPill> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didUpdateWidget(covariant _NewPostsPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.loading ? Tween<double>(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)) : null;
    final label = widget.loading
        ? tr('Cargando publicaciones…')
        : (widget.count == 1 ? tr('1 publicación nueva') : tr('{n} publicaciones nuevas', {'n': widget.count > 98 ? '99+' : widget.count}));
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        gradient: Tx.brand,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .4), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (widget.loading)
          const SizedBox(width: 16, height: 16, child: CupertinoActivityIndicator(radius: 8, color: Colors.white))
        else
          const Icon(CupertinoIcons.arrow_up, size: 15, color: Colors.white),
        const SizedBox(width: 8),
        Text(label, style: Tx.body(13.5, weight: FontWeight.w700, color: Colors.white)),
      ]),
    );
    return GestureDetector(
      onTap: widget.loading ? null : widget.onTap,
      child: scale == null ? child : ScaleTransition(scale: scale, child: child),
    );
  }
}

/// Separador antes de «Sugerencias para ti» (el feed continúa con todo lo demás, del más reciente al más antiguo).
class _SuggestedDivider extends StatelessWidget {
  const _SuggestedDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(children: [
        Row(children: [
          Expanded(child: Divider(color: Tx.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(CupertinoIcons.sparkles, size: 14, color: Tx.accent),
              const SizedBox(width: 6),
              Text(tr('Sugerencias para ti'), style: Tx.body(13, weight: FontWeight.w700, color: Tx.muted)),
            ]),
          ),
          Expanded(child: Divider(color: Tx.border)),
        ]),
        const SizedBox(height: 4),
        Text(tr('Ya viste lo más reciente. Sigue con más publicaciones de TREVIX.'), style: Tx.body(12.5, color: Tx.subtle)),
      ]),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.onClose, this.actionLabel, this.onAction});

  final IconData icon;
  final String text;
  final VoidCallback? onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Panel(
      gradient: true,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(children: [
        Icon(icon, color: Tx.accent, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: Tx.body(13.5, height: 1.4)),
            if (actionLabel != null)
              GestureDetector(
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(actionLabel!, style: Tx.body(13.5, weight: FontWeight.w700, color: Tx.accent)),
                ),
              ),
          ]),
        ),
        if (onClose != null) IconButton(onPressed: onClose, icon: Icon(CupertinoIcons.xmark, size: 16, color: Tx.muted)) else const SizedBox(width: 8),
      ]),
    );
  }
}

class _TabBone extends StatelessWidget {
  const _TabBone({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return TxShimmer(
      child: Container(
        width: width,
        height: 34,
        decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}

/// Pestaña del feed. Sin seleccionar, con liquid glass es cristal; si no, superficie sólida.
class _FeedTabChip extends StatelessWidget {
  const _FeedTabChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final liquid = !selected && Appearance.instance.liquidGlass;
    final chip = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      decoration: BoxDecoration(
        gradient: selected ? Tx.brand : null,
        color: selected || liquid ? null : Tx.surface3,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected || liquid ? Colors.transparent : Tx.border),
      ),
      child: Text(label, style: Tx.body(13.5, weight: FontWeight.w600, color: selected ? Colors.white : (liquid ? Tx.onGlassMuted : Tx.muted))),
    );
    final body = GestureDetector(
      onTap: onTap,
      child: liquid ? LiquidGlass(borderRadius: BorderRadius.circular(20), child: chip) : chip,
    );
    return Appearance.instance.liquidGlass ? LiquidGlassPress(child: body) : body;
  }
}
