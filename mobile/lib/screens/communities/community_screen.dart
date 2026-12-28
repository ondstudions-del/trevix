import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import '../../widgets/tx_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/post_card.dart';
import '../../widgets/report_sheet.dart';
import '../../widgets/share_sheet.dart';
import '../ads/ads_screen.dart';
import '../../widgets/ond_ad_chrome.dart';
import '../../widgets/ond_ad_meta.dart';
import 'community_form_screen.dart';
import 'community_invite_screen.dart';
import 'community_members_screen.dart';
import 'community_settings_screen.dart';
import 'community_widgets.dart';

import '../../widgets/emoji_text.dart';
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.slugOrId, this.requests = false});

  final String slugOrId;

  /// Abre las solicitudes pendientes al entrar (desde un aviso).
  final bool requests;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  Community? _community;
  Object? _error;
  String _sort = 'recent';
  Paged<Post>? _posts;
  Paged<Post>? _products;
  bool _busy = false;
  User? _invitedBy;
  bool _inviteDirect = false;
  final _scroll = ScrollController();
  final _postAds = OndAdBinding();

  bool get _productCatalog => _community?.isSales == true && _sort == 'products';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _posts?.dispose();
    _products?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('communities/${Uri.encodeComponent(widget.slugOrId)}');
      if (!mounted) return;
      final c = Community.fromJson(res.map);
      final changedAccess = _community?.access?.canView != c.access?.canView;
      final invitation = asMap(res.map['invitation']);
      setState(() {
        _community = c;
        _error = null;
        _invitedBy = invitation['from'] is Map ? User.fromJson(asMap(invitation['from'])) : null;
        _inviteDirect = asBool(invitation['direct']);
      });
      if (_posts == null) {
        _makePosts();
        if (widget.requests && (c.access?.manager ?? false) && c.pendingRequests > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _members(c);
          });
        }
      } else if (changedAccess) {
        _posts!.refresh();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _makePosts() {
    final old = _posts;
    late final Paged<Post> paged;
    paged = Paged<Post>(
      'communities/${_community!.slug}/posts',
      Post.fromJson,
      query: {'sort': _sort},
      onMeta: (meta) => _postAds.onPagedMeta(paged, meta),
    );
    setState(() => _posts = paged);
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _makeProducts() {
    final old = _products;
    setState(() => _products = Paged<Post>('communities/${_community!.slug}/products', Post.fromJson));
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _apply(ApiResponse res) {
    if (!mounted) return;
    toast(context, '${res.map['message'] ?? tr('Listo.')}');
    if (res.map['community'] is Map) {
      final c = Community.fromJson(asMap(res.map['community']));
      final changedAccess = _community?.access?.canView != c.access?.canView;
      setState(() => _community = c);
      if (changedAccess) _posts?.refresh();
    } else {
      _load();
    }
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    try {
      final res = await api.post('communities/${_community!.id}/join');
      _invitedBy = null;
      _apply(res);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _leave() async {
    final c = _community!;
    final pending = c.access?.pending ?? false;
    if (!pending &&
        !await confirm(context, tr('Salir de {name}', {'name': c.name}), c.isPrivate ? tr('Para volver tendrás que enviar otra solicitud.') : tr('Podrás volver a unirte cuando quieras.'),
            action: tr('Salir'), destructive: true)) {
      return;
    }
    setState(() => _busy = true);
    try {
      _apply(await api.delete('communities/${c.id}/membership'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _compose() async {
    final post = await openComposer(context, community: _community);
    if (post == null) return;
    if (_sort == 'recent') _posts?.insert(post);
    if (_sort == 'products' || _community?.isSales == true) _products?.insert(post);
  }

  void _menu(Community c) {
    final link = c.webUrl.isNotEmpty ? c.webUrl : '';
    actionSheet(context, [
      if (c.access?.member ?? false) SheetAction(tr('Invitar amigos'), CupertinoIcons.person_add, () => _invite(c)),
      if (link.isNotEmpty)
        SheetAction(tr('Compartir'), CupertinoIcons.share, () => showShareSheet(
              context,
              url: link,
              title: tr('Únete a «{name}» en TREVIX', {'name': c.name}),
              extra: [shareToChatAction(context, url: link, title: c.name)],
            )),
      if (link.isNotEmpty)
        SheetAction(tr('Copiar enlace'), CupertinoIcons.link, () {
          Clipboard.setData(ClipboardData(text: link));
          toast(context, tr('Enlace copiado.'));
        }),
      if (c.access?.manager ?? false)
        SheetAction(tr('Miembros y solicitudes'), CupertinoIcons.person_3, () => _members(c)),
      if (c.access?.owner ?? false)
        SheetAction(tr('Editar comunidad'), CupertinoIcons.pencil, () => _edit(c)),
        if (c.access?.manager == true)
          SheetAction(tr('Configuración de la comunidad'), CupertinoIcons.gear, () => push(context, CommunitySettingsScreen(community: c), fullscreen: true)),
      if (!(c.access?.owner ?? false))
        SheetAction(tr('Reportar comunidad'), CupertinoIcons.flag, () => showReportSheet(context, 'community', c.id), destructive: true),
    ]);
  }

  void _invite(Community c) => push(context, CommunityInviteScreen(community: c));

  Future<void> _edit(Community c) async {
    final updated = await push<Community>(context, CommunityFormScreen(community: c), fullscreen: true);
    if (updated != null && mounted) setState(() => _community = updated);
    _load();
  }

  Future<void> _members(Community c) async {
    await push(context, CommunityMembersScreen(community: c));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = _community;
    final posts = _productCatalog ? _products : _posts;
    if (c == null || posts == null) {
      if (c != null && _productCatalog && _products == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _makeProducts();
        });
      }
      return Scaffold(
        appBar: GlassBar(title: tr('Comunidad')),
            body: TxSwitcher(state: _error != null ? 'error' : 'loading', child: _error != null
            ? (_error is ApiException && (_error as ApiException).status == 404
                ? EmptyState(icon: CupertinoIcons.person_3, title: tr('Comunidad no disponible'), message: tr('Puede que ya no exista o que esté suspendida.'))
                : ErrorState(error: _error!, onRetry: () {
                    setState(() => _error = null);
                    _load();
                  }))
            : const Loading()),
      );
    }
    final access = c.access;
    return Scaffold(
      floatingActionButton: (access?.canPost ?? false)
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: _compose,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    gradient: Tx.brand,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .45), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: const Icon(CupertinoIcons.add, color: Colors.white, size: 28),
                ),
              ),
            )
          : null,
      body: Stack(children: [
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 700) posts.loadMore();
            return false;
          },
          child: CustomScrollView(
            controller: _scroll,
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              TxSliverRefresh(onRefresh: () async {
                await Future.wait([_load(), posts.refresh()]);
              }),
              SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_cover(c), _header(c)])),
              SliverToBoxAdapter(
                child: Container(
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Tx.border))),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(children: [
                    PillChip(label: tr('Recientes'), icon: CupertinoIcons.clock, selected: _sort == 'recent', onTap: () {
                      if (_sort == 'recent') return;
                      _sort = 'recent';
                      _makePosts();
                    }),
                    const SizedBox(width: 8),
                    PillChip(label: tr('Populares'), icon: CupertinoIcons.flame, selected: _sort == 'popular', onTap: () {
                      if (_sort == 'popular') return;
                      _sort = 'popular';
                      _makePosts();
                    }),
                    if (c.isSales) ...[
                      const SizedBox(width: 8),
                      PillChip(label: tr('Productos'), icon: CupertinoIcons.cart, selected: _sort == 'products', onTap: () {
                        if (_sort == 'products') return;
                        _sort = 'products';
                        _makeProducts();
                      }),
                    ],
                  ]),
                ),
              ),
              ListenableBuilder(
                listenable: posts,
                builder: (context, _) {
                  if (!posts.loaded && !posts.loading) Future.microtask(posts.refresh);
                  return PagedSliver<Post>(
                    paged: posts,
                    itemBuilder: (context, post, i) {
                      Widget card = Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 10 : 0),
                        child: postBuilder(posts)(context, post, i),
                      );
                      final labelAd = _sort != 'products' ? _postAds.labeledPost[post.id] : null;
                      if (labelAd != null) card = SponsoredPostChrome(ad: labelAd, child: card);
                      final ad = _sort != 'products' ? _postAds.afterPostId[post.id] : null;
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
                    privateState: EmptyState(
                      icon: CupertinoIcons.lock_fill,
                      title: tr('Comunidad privada'),
                      message: tr('Solo los miembros pueden ver las publicaciones. Envía una solicitud para unirte.'),
                    ),
                    empty: EmptyState(
                      icon: _productCatalog ? CupertinoIcons.cart : CupertinoIcons.square_pencil,
                      title: _productCatalog ? tr('Sin productos aún') : tr('Aún no hay publicaciones'),
                      message: _productCatalog
                          ? ((access?.canPost ?? false) ? tr('Publica el primer producto de esta tienda.') : tr('Únete para ver el catálogo.'))
                          : ((access?.canPost ?? false) ? tr('Sé la primera persona en publicar aquí.') : tr('Únete para participar.')),
                    ),
                  );
                },
              ),
              const SliverPadding(padding: EdgeInsets.only(bottom: 120)),
            ],
          ),
        ),
        _topBar(c),
      ]),
    );
  }

  Widget _topBar(Community c) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: ListenableBuilder(
        listenable: _scroll,
        builder: (context, _) {
          final offset = _scroll.hasClients ? _scroll.offset : 0.0;
          final t = ((offset - 110) / 60).clamp(0.0, 1.0).toDouble();
          return Container(
            color: Tx.bg.withAlpha((t * 235).round()),
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 52,
                child: Row(children: [
                  const SizedBox(width: 10),
                  _RoundIcon(icon: CupertinoIcons.chevron_back, onTap: () => Navigator.of(context).maybePop()),
                  Expanded(
                    child: Opacity(
                      opacity: t,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: TxEmojiText(c.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(17))),
                        if (c.isVerified) ...[const SizedBox(width: 5), const VerifiedBadge(size: 16)],
                      ]),
                    ),
                  ),
                  _RoundIcon(icon: CupertinoIcons.ellipsis, onTap: () => _menu(c)),
                  const SizedBox(width: 10),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _cover(Community c) {
    final top = MediaQuery.of(context).padding.top;
    return SizedBox(
      height: 140 + top,
      child: Stack(fit: StackFit.expand, children: [
        if (c.coverUrl != null)
          NetImage(c.coverUrl)
        else
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Tx.purple700, Tx.blue, Color(0xFF0E7490)]),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withAlpha(110), Colors.transparent, Tx.bg.withAlpha(210)],
              stops: const [0, .45, 1],
            ),
          ),
        ),
      ]),
    );
  }

  Widget _header(Community c) {
    final access = c.access;
    final member = access?.member ?? false;
    final pending = access?.pending ?? false;
    final banned = access?.banned ?? false;
    Widget action;
    if (access?.owner ?? false) {
      action = SoftButton(label: tr('Editar'), icon: CupertinoIcons.pencil, onPressed: () => _edit(c));
    } else if (banned) {
      action = SoftButton(label: tr('Vetado'), icon: CupertinoIcons.nosign, color: Tx.danger, onPressed: null);
    } else if (member) {
      action = SoftButton(label: tr('Miembro'), icon: CupertinoIcons.checkmark_alt, loading: _busy, onPressed: _leave);
    } else if (pending) {
      action = SoftButton(label: tr('Solicitud enviada'), icon: CupertinoIcons.clock, loading: _busy, onPressed: _leave);
    } else {
      action = GradientButton(label: c.isPrivate && !(_invitedBy != null && _inviteDirect) ? tr('Solicitar') : tr('Unirme'), expand: false, height: 40, loading: _busy, onPressed: _join);
    }
    final inviter = !member && !pending && !banned ? _invitedBy : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Transform.translate(
            offset: const Offset(0, -28),
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: Tx.bg, width: 4)),
              child: CommunityAvatar(community: c, size: 84),
            ),
          ),
          const Spacer(),
          Padding(padding: const EdgeInsets.only(bottom: 30), child: action),
        ]),
        Transform.translate(
          offset: const Offset(0, -16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: TxEmojiText(c.name, style: Tx.display(24))),
              if (c.isVerified) ...[const SizedBox(width: 6), const VerifiedBadge(size: 20)],
            ]),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              _Tag(icon: CupertinoIcons.tag, text: tr(c.category)),
              _Tag(icon: c.isPrivate ? CupertinoIcons.lock_fill : CupertinoIcons.globe, text: c.isPrivate ? tr('Privada') : tr('Pública')),
              if (c.role == 'owner') _Tag(icon: CupertinoIcons.star_fill, text: tr('Administras'), accent: true),
              if (c.role == 'moderator') _Tag(icon: CupertinoIcons.shield_lefthalf_fill, text: tr('Moderas'), accent: true),
            ]),
            if (c.description.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(c.description.trim(), style: Tx.body(15, height: 1.45)),
            ],
            const SizedBox(height: 14),
            Row(children: [
              _Stat(value: c.membersCount, label: c.membersCount == 1 ? tr('miembro') : tr('miembros'), onTap: (access?.canView ?? false) ? () => _members(c) : null),
              _Stat(value: c.postsCount, label: c.postsCount == 1 ? tr('publicación') : tr('publicaciones')),
            ]),
            if (member) ...[
              const SizedBox(height: 10),
              GradientButton(label: tr('Invitar'), icon: CupertinoIcons.person_add_solid, height: 42, onPressed: () => _invite(c)),
            ],
            if (inviter != null) ...[
              const SizedBox(height: 10),
              Panel(
                gradient: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Avatar(user: inviter, size: 40, onTap: () => openProfile(context, inviter.username)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TxEmojiText(
                      tr('{name} te está invitando a unirte a esta comunidad.', {'name': inviter.displayName}),
                      style: Tx.body(14, weight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GradientButton(
                    label: _inviteDirect ? tr('Unirme') : tr('Solicitar'),
                    expand: false,
                    height: 36,
                    loading: _busy,
                    onPressed: _join,
                  ),
                ]),
              ),
            ],
            if ((access?.manager ?? false) && c.pendingRequests > 0) ...[
              const SizedBox(height: 10),
              Panel(
                gradient: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () => _members(c),
                child: Row(children: [
                  Icon(CupertinoIcons.person_badge_plus, color: Tx.accent),
                  const SizedBox(width: 10),
                  Expanded(child: Text(plural(c.pendingRequests, 'solicitud pendiente', 'solicitudes pendientes'), style: Tx.body(14.5, weight: FontWeight.w600))),
                  Icon(CupertinoIcons.chevron_right, size: 16, color: Tx.muted),
                ]),
              ),
            ],
            if (c.ownerUsername != null) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => openProfile(context, c.ownerUsername!),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${tr('Creada por')} ', style: Tx.body(13, color: Tx.subtle)),
                  TextSpan(text: c.ownerName ?? '@${c.ownerUsername}', style: Tx.body(13, weight: FontWeight.w600, color: Tx.accent)),
                  if (c.createdAt != null) TextSpan(text: ' · ${monthYear(c.createdAt)}', style: Tx.body(13, color: Tx.subtle)),
                ])),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text, this.accent = false});

  final IconData icon;
  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        gradient: accent ? Tx.brandSoft : null,
        color: accent ? null : Tx.surface3,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: accent ? Tx.alpha(Tx.purple500, .4) : Tx.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: accent ? Tx.accent : Tx.muted),
        const SizedBox(width: 5),
        Text(text, style: Tx.body(12.5, weight: FontWeight.w600, color: accent ? Tx.accent : Tx.muted)),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.onTap});

  final int value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(16), border: Border.all(color: Tx.border)),
          child: Column(children: [
            Text(compact(value), style: Tx.display(19)),
            const SizedBox(height: 2),
            Text(label, style: Tx.body(12, color: Tx.muted)),
          ]),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: Colors.black.withAlpha(100), shape: BoxShape.circle, border: Border.all(color: Colors.white.withAlpha(30))),
        child: Icon(icon, color: Colors.white, size: 19),
      ),
    );
  }
}
