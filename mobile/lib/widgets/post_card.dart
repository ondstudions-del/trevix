import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/adult_consent.dart';
import '../core/api.dart';
import '../core/catalog.dart';
import '../core/events.dart';
import '../core/feed_sound.dart';
import '../core/haptics.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/livekit_nav.dart';
import '../core/nav.dart';
import '../core/routes.dart';
import '../core/session.dart';
import '../core/signals.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../screens/ads/ads_screen.dart';
import '../screens/messages/send_post_screen.dart';
import '../screens/playlists/playlist_screens.dart';
import '../screens/messages/chat_screen.dart';
import '../screens/reels/reels_screen.dart';
import '../screens/wallet/gifts_screen.dart';
import '../screens/wallet/collaborator_screen.dart';
import '../screens/xmas/xmas_tree_screen.dart';
import '../screens/xmas/xmas_widgets.dart';
import 'common.dart';
import 'content_gate.dart';
import 'event_card.dart';
import 'gif_picker.dart';
import 'media.dart';
import 'liquid_glass.dart';
import 'particle_reveal.dart';
import 'post_media_viewer.dart';
import 'post_translation.dart';
import 'tx_motion.dart';
import 'report_sheet.dart';
import 'rich_body.dart';
import 'share_sheet.dart';
import 'post_music.dart';
import 'link_preview.dart';
import 'youtube_card.dart';

import 'emoji_text.dart';
/// Tarjeta de publicación o hilo, con me gusta y guardado optimistas y el menú de acciones.
class PostCard extends StatefulWidget {
  const PostCard({super.key, required this.post, this.onRemoved, this.onReplaced, this.detail = false, this.onComment, this.showPinned = false});

  /// En el perfil, muestra la marca «Anclada».
  final bool showPinned;

  final Post post;
  final VoidCallback? onRemoved;
  final ValueChanged<Post>? onReplaced;
  final bool detail;
  final VoidCallback? onComment;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> with SingleTickerProviderStateMixin {
  late final AnimationController _heart = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _likeBusy = false;
  bool _saveBusy = false;
  bool _adultRevealed = false;

  /// Traducción con IX: la del texto actual (si se edita la publicación deja de valer) y si se está mostrando.
  PostTranslation? _translation;
  String? _translatedBody;
  bool _translating = false;
  bool _showTranslation = false;

  Post get p => widget.post;
  bool get _adultOk => _adultRevealed || AdultConsent.instance.accepted(p.user.id);
  bool get _needsAdultGate => p.adultGate && !_adultOk && !p.locked;

  Future<void> _contactSeller(PostListing listing) async {
    final digits = listing.contactValue?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (listing.contactType == 'whatsapp' && digits.isNotEmpty) {
      final uri = Uri.parse('https://wa.me/$digits');
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (mounted) toastError(context, tr('No pudimos abrir WhatsApp.'));
      }
      return;
    }
    if (listing.contactType == 'phone' && listing.contactValue != null && listing.contactValue!.trim().isNotEmpty) {
      final uri = Uri.parse('tel:${listing.contactValue!.trim()}');
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (mounted) toastError(context, tr('No pudimos iniciar la llamada.'));
      }
      return;
    }
    if (!mounted) return;
    push(context, ChatScreen(user: p.user));
  }

  Widget _listingBanner(PostListing listing) {
    final contactLabel = switch (listing.contactType) {
      'whatsapp' => 'WhatsApp',
      'phone' => tr('Teléfono'),
      _ => tr('Mensaje TREVIX'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 10, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: Tx.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(CupertinoIcons.cart, size: 16, color: Tx.accent),
            const SizedBox(width: 6),
            Expanded(child: Text(listing.title, style: Tx.body(15, weight: FontWeight.w700))),
          ]),
          const SizedBox(height: 4),
          Text(listing.priceLabel, style: Tx.body(16, weight: FontWeight.w800, color: Tx.accent)),
          Text('${tr(listing.productCategory)} · $contactLabel', style: Tx.body(12.5, color: Tx.muted)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _contactSeller(listing),
              child: Text(tr('Contactar vendedor'), style: Tx.body(13.5, weight: FontWeight.w700, color: Tx.accent)),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _translate() async {
    final body = p.body.trim();
    if (body.isEmpty || _translating) return;
    if (_translation != null && _translatedBody == body) {
      setState(() => _showTranslation = !_showTranslation);
      return;
    }
    setState(() => _translating = true);
    try {
      final t = await translatePost(p.id, body);
      if (!mounted) return;
      setState(() {
        _translation = t;
        _translatedBody = body;
        _showTranslation = !t.sameLanguage;
      });
      if (t.sameLanguage) toast(context, tr('Esta publicación ya está en {lang}.', {'lang': languageName(Lang.instance.code)}));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _translating = false);
  }

  /// «Ver traducción» · «Traduciendo…» · «Ver original · Traducido del inglés con IX».
  Widget _translationLink(String body, {bool onColor = false}) {
    final t = _translatedBody == body ? _translation : null;
    if (t != null && t.sameLanguage) return const SizedBox.shrink();
    final shown = _showTranslation && t != null;
    final color = onColor ? Colors.white.withAlpha(220) : Tx.accent;
    final label = _translating ? tr('Traduciendo…') : (shown ? tr('Ver original') : tr('Ver traducción'));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _translate,
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.globe, size: 13, color: color),
          const SizedBox(width: 5),
          Text(label, style: Tx.body(13, weight: FontWeight.w600, color: color)),
          if (shown) ...[
            Text('  ·  ', style: Tx.body(12, color: onColor ? Colors.white70 : Tx.subtle)),
            Flexible(
              child: Text(t.credit, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, color: onColor ? Colors.white70 : Tx.subtle)),
            ),
          ],
        ]),
      ),
    );
  }

  /// Tiempo en pantalla (al menos media tarjeta visible) para los intereses de «Para ti».
  final ScreenTime _time = ScreenTime();
  ScrollPosition? _scrollPosition;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scrollPosition) {
      _scrollPosition?.removeListener(_queueCheck);
      _scrollPosition = position?..addListener(_queueCheck);
    }
    _wasOnScreen = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOnScreen());
  }

  Timer? _checkTimer;
  bool? _wasOnScreen;

  void _queueCheck() {
    _checkTimer ??= Timer(const Duration(milliseconds: 120), () {
      _checkTimer = null;
      _checkOnScreen();
    });
  }

  /// Canción que suena sola mientras la publicación está a la vista: la de las fotos y textos (no la de los videos,
  /// que se escucha en los reels).
  Song? get _autoSong {
    final song = p.song;
    return song != null && song.available && !p.hasVideo && !_dismissed ? song : null;
  }

  String get _soundKey => 'feed:${p.id}';

  void _checkOnScreen() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final active = (ModalRoute.of(context)?.isCurrent ?? true) && TickerMode.valuesOf(context).enabled;
    final top = box.localToGlobal(Offset.zero).dy;
    final height = box.size.height;
    final screen = MediaQuery.sizeOf(context).height;
    final visible = (math.min(top + height, screen) - math.max(top, 0.0)).clamp(0.0, height);
    final onScreen = active && height > 0 && (visible / height >= .5 || visible >= screen * .5);
    if (onScreen == _wasOnScreen) return;
    _wasOnScreen = onScreen;
    final song = _autoSong;
    if (song != null && onScreen) {
      feedSound.show(_soundKey, song);
    } else {
      feedSound.hide(_soundKey);
    }
    if (p.isAuthor) return;
    if (onScreen) {
      _time.start();
    } else if (_time.running) {
      Signals.view(p, _time.stop());
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_queueCheck);
    _checkTimer?.cancel();
    feedSound.hide(_soundKey);
    if (_time.running) Signals.view(p, _time.stop());
    _heart.dispose();
    if (_viewerContext == null) _viewerTick.dispose();
    super.dispose();
  }

  /// «No me importa»: la tarjeta queda como un aviso con «Deshacer» y la publicación sale del feed y de los reels.
  bool _dismissed = false;
  bool _spoilerOpen = false;

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_viewerContext != null && !identical(oldWidget.post, widget.post)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _viewerTick.value++;
      });
    }
    if (!identical(oldWidget.post, widget.post)) _wasOnScreen = null;
    if (oldWidget.post.id != widget.post.id) {
      _spoilerOpen = false;
      _adultRevealed = false;
    }
  }
  bool _followBusy = false;
  bool _dismissBusy = false;

  Future<void> _notInterested(bool active) async {
    if (_dismissBusy) return;
    _dismissBusy = true;
    try {
      if (active) {
        await api.post('posts/${p.id}/not-interested');
      } else {
        await api.delete('posts/${p.id}/not-interested');
      }
      if (active) _closeViewer();
      if (mounted) setState(() => _dismissed = active);
      if (active) feedSound.hide(_soundKey);
      _wasOnScreen = null;
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    _dismissBusy = false;
  }

  bool _voting = false;

  Future<void> _followFromAvatar() async {
    final rel = p.user.relation ??= Relation();
    if (_followBusy || rel.following || rel.requested) return;
    setState(() => _followBusy = true);
    TxHaptic.tap();
    try {
      final res = await api.post('users/${p.user.id}/follow');
      final data = res.map;
      if (data['relation'] is Map) {
        p.user.relation = Relation.fromJson(Map<String, dynamic>.from(data['relation'] as Map));
      } else {
        rel.following = !p.user.isPrivate;
        rel.requested = p.user.isPrivate;
      }
      if (mounted) context.read<AppState>().refreshCounts();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _followBusy = false);
  }

  Future<void> _vote(PollOption option) async {
    if (_voting) return;
    setState(() => _voting = true);
    try {
      final res = await api.post('posts/${p.id}/poll', {'option_id': option.id});
      p.poll = PostPoll.fromJson(res.map);
      TxHaptic.tap();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _voting = false);
  }

  Future<void> _like({bool fromDoubleTap = false}) async {
    if (fromDoubleTap) {
      _heart.forward(from: 0);
      if (p.liked) return;
    }
    if (_likeBusy) return;
    _likeBusy = true;
    final was = p.liked;
    final willLike = !was;
    TxHaptic.like();
    // Optimista: el corazón y el contador cambian al instante.
    setState(() {
      p.liked = willLike;
      p.likes += was ? -1 : 1;
    });
    if (willLike) {
      _heart.forward(from: 0);
    }
    try {
      final res = was ? await api.delete('posts/${p.id}/like') : await api.post('posts/${p.id}/like');
      p.liked = asBool(res.map['liked']);
      p.likes = asInt(res.map['count'], p.likes);
    } catch (e) {
      p.liked = was;
      p.likes += was ? 1 : -1;
      if (mounted) toastError(context, e);
    }
    _likeBusy = false;
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    if (_saveBusy) return;
    _saveBusy = true;
    final was = p.saved;
    TxHaptic.tap();
    setState(() => p.saved = !was);
    try {
      final res = was ? await api.delete('posts/${p.id}/save') : await api.post('posts/${p.id}/save');
      p.saved = asBool(res.map['saved']);
      p.saves = asInt(res.map['count'], p.saves);
      if (mounted) toast(context, p.saved ? tr('Guardado en tu colección.') : tr('Quitado de guardados.'));
    } catch (e) {
      p.saved = was;
      if (mounted) toastError(context, e);
    }
    _saveBusy = false;
    if (mounted) setState(() {});
  }

  Future<void> _subscribeExclusive() async {
    final price = p.subscribePrice;
    final days = p.subscribeDays;
    if (price == null || days == null) {
      openProfile(context, p.user.username);
      return;
    }
    final until = await subscribeTo(context, p.user, price, days);
    if (until != null && mounted) {
      setState(() => p.locked = false);
      widget.onReplaced?.call(p);
    }
  }

  Future<void> _share() async {
    final target = p.shared ?? p;
    if (p.sharedUnavailable && p.shared == null) {
      toast(context, tr('La publicación original ya no está disponible.'), error: true);
      return;
    }
    final text = plainText(target.body.trim());
    await showShareSheet(
      context,
      url: target.webUrl,
      imageUrl: shareImageForPost(target),
      title: text.isEmpty
          ? tr('{name} en TREVIX', {'name': target.user.displayName})
          : tr('{name} en TREVIX: {text}', {'name': target.user.displayName, 'text': text.length > 120 ? '${text.substring(0, 119)}…' : text}),
      onShared: () {
        Signals.share(target);
        if (mounted) setState(() => p.shares += 1);
      },
      extra: [
        SheetAction(tr('Enviar por mensaje'), CupertinoIcons.paperplane, () async {
          await openSendPost(context, target);
          if (mounted) setState(() => p.shares += 1);
        }),
        if (target.visibility != 'subscribers')
          SheetAction(tr('Compartir en TREVIX'), CupertinoIcons.arrow_2_squarepath, () async {
            final created = await openComposer(context, share: target);
            if (created != null && mounted) {
              setState(() => p.shares += 1);
            }
          }),
      ],
    );
  }

  final _viewerTick = ValueNotifier<int>(0);
  BuildContext? _viewerContext;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (_viewerContext != null) _viewerTick.value++;
  }

  Future<void> _openViewer(int index) async {
    final post = p;
    await pushFade(
      context,
      Builder(builder: (ctx) {
        _viewerContext = ctx;
        return PostMediaViewer(
          post: post,
          initial: index,
          current: () => mounted ? p : post,
          changes: _viewerTick,
          actions: () => mounted ? _menuActions() : const [],
          onLike: () async {
            if (mounted) await _like();
          },
          onShare: () async {
            if (mounted) await _share();
          },
          onChanged: () {
            if (mounted) setState(() {});
          },
        );
      }),
    );
    _viewerContext = null;
    if (mounted) {
      setState(() {});
    } else {
      Future<void>.delayed(const Duration(milliseconds: 400), _viewerTick.dispose);
    }
  }

  void _closeViewer() {
    final ctx = _viewerContext;
    if (ctx == null || !ctx.mounted) return;
    final route = ModalRoute.of(ctx);
    if (route != null && route.isActive) Navigator.of(ctx).removeRoute(route);
  }

  void _menu() => actionSheet(context, _menuActions());

  List<SheetAction> _menuActions() {
    final actions = <SheetAction>[];
    if (p.isAuthor) {
      final change = postPinChanged.value;
      if (change != null && change.$1 == p.user.id) p.pinned = change.$2 == p.id ? change.$3 : false;
      if (!p.temporary) {
        actions.add(SheetAction(
          p.pinned ? tr('Desanclar') : tr('Anclar en el perfil'),
          p.pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin,
          _togglePin,
        ));
      }
      if (!p.isShare) {
        actions.add(SheetAction(tr('Editar'), CupertinoIcons.pencil, () async {
          final edited = await openComposer(context, edit: p);
          if (edited != null) widget.onReplaced?.call(edited);
        }));
      }
      if (p.hasVideo && !p.isShare && (context.read<AppState>().me?.user.isCreator ?? false)) {
        actions.add(SheetAction(tr('Agregar a una lista'), CupertinoIcons.list_bullet, () => showPlaylistPicker(context, p)));
      }
      if (!p.isShare && p.visibility == 'public' && p.community == null) {
        actions.add(SheetAction(tr('Promocionar con ODA-DS'), CupertinoIcons.speaker_2, () {
          push(context, AdsScreen(kind: 'post', targetId: p.id));
        }));
      }
      actions.add(SheetAction(tr('Eliminar'), CupertinoIcons.trash, _delete, destructive: true));
    }
    final community = p.community;
    if (community != null && community.canModerate && !p.isAuthor) {
      actions.add(SheetAction(tr('Quitar de la comunidad'), CupertinoIcons.minus_circle, () async {
        if (!await confirm(context, tr('Quitar de «{community}»', {'community': community.name}), tr('La publicación dejará de verse en la comunidad.'),
            action: tr('Quitar'), destructive: true)) {
          return;
        }
        try {
          await api.delete('communities/${community.id}/posts/${p.id}');
          _closeViewer();
          widget.onRemoved?.call();
          if (mounted) toast(context, tr('Quitaste la publicación de la comunidad.'));
        } catch (e) {
          if (mounted) toastError(context, e);
        }
      }, destructive: true));
    }
    final publicPost = p.visibility == 'public' && !p.isShare;
    if ((context.read<AppState>().me?.isAdmin ?? false) && (publicPost || p.featured)) {
      actions.add(SheetAction(p.featured ? tr('Quitar de destacadas') : tr('Destacar publicación'), CupertinoIcons.star, _feature));
    }
    final staff = context.read<AppState>().me;
    if (staff != null && staff.isStaff && !p.isAuthor) {
      actions.add(SheetAction(tr('Marcar +18'), CupertinoIcons.exclamationmark_shield, () => _setPostAdult('adult')));
      actions.add(SheetAction(tr('Marcar contenido explícito'), CupertinoIcons.eye_slash, () => _setPostAdult('explicit')));
      if (p.isAdult) {
        actions.add(SheetAction(tr('Quitar marca +18'), CupertinoIcons.checkmark_shield, () => _setPostAdult(null)));
      }
    }
    actions.add(SheetAction(tr('Copiar enlace'), CupertinoIcons.link, () {
      Clipboard.setData(ClipboardData(text: p.webUrl));
      toast(context, tr('Enlace copiado.'));
    }));
    if (p.body.trim().isNotEmpty) {
      final translated = _showTranslation && _translatedBody == p.body.trim();
      actions.add(SheetAction(translated ? tr('Ver original') : tr('Traducir'), CupertinoIcons.globe, _translate));
    }
    if (p.body.isNotEmpty) {
      actions.add(SheetAction(tr('Copiar texto'), CupertinoIcons.doc_on_doc, () {
        Clipboard.setData(ClipboardData(text: p.body));
        toast(context, tr('Texto copiado.'));
      }));
    }
    if (!p.isAuthor) {
      actions.insert(0, SheetAction(tr('No me importa'), CupertinoIcons.eye_slash, () => _notInterested(true)));
      actions.add(SheetAction(tr('Ver perfil de @{username}', {'username': p.user.username}), CupertinoIcons.person, () => openProfile(context, p.user.username)));
      actions.add(SheetAction(tr('Reportar'), CupertinoIcons.flag, () => showReportSheet(context, 'post', p.id), destructive: true));
    }
    return actions;
  }

  Future<void> _setPostAdult(String? label) async {
    try {
      final res = await api.post('admin/posts/${p.id}/adult', {'label': label ?? 'none'});
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      final fresh = await api.get('posts/${p.id}');
      if (!mounted) return;
      widget.onReplaced?.call(Post.fromJson(fresh.map));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('Eliminar publicación'), tr('Se eliminará para siempre junto con sus comentarios.'),
        action: tr('Eliminar'), destructive: true)) {
      return;
    }
    try {
      await api.delete('posts/${p.id}');
      _closeViewer();
      widget.onRemoved?.call();
      if (mounted) toast(context, tr('Publicación eliminada.'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _togglePin() async {
    final post = p;
    final was = post.pinned;
    try {
      final res = was ? await api.delete('posts/${post.id}/pin') : await api.post('posts/${post.id}/pin');
      post.pinned = asBool(res.map['pinned']);
      postPinChanged.value = (post.user.id, post.id, post.pinned);
      if (mounted) {
        setState(() {});
        toast(context, asStr(res.map['message'], post.pinned ? tr('Anclaste la publicación en tu perfil.') : tr('Desanclaste la publicación.')));
      }
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _feature() async {
    final was = p.featured;
    try {
      final res = was ? await api.delete('admin/posts/${p.id}/feature') : await api.post('admin/posts/${p.id}/feature');
      setState(() => p.featured = !was);
      if (mounted) toast(context, asStr(res.map['message'], was ? tr('Ya no está destacada.') : tr('Publicación destacada.')));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Widget _dismissedNote() {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(20), border: Border.all(color: Tx.border)),
      child: Row(children: [
        Icon(CupertinoIcons.eye_slash, size: 18, color: Tx.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(tr('Ocultamos esta publicación. Verás menos contenido como este.'), style: Tx.body(13.5, color: Tx.muted))),
        TextButton(onPressed: () => _notInterested(false), child: Text(tr('Deshacer'))),
      ]),
    );
  }

  Widget _poll(PostPoll poll) {
    final canVote = !poll.showResults && !poll.ended;
    final left = poll.endsAt?.difference(DateTime.now());
    final when = poll.ended || left == null || left.isNegative
        ? tr('Encuesta terminada')
        : left.inHours < 1
            ? tr('Quedan {n} min', {'n': '${math.max(1, left.inMinutes)}'})
            : left.inDays < 1
                ? tr('Quedan {n} h', {'n': '${left.inHours}'})
                : (left.inDays == 1 ? tr('Queda {n} día', {'n': '1'}) : tr('Quedan {n} días', {'n': '${left.inDays}'}));
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final option in poll.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: canVote
                ? OutlinedButton(
                    onPressed: _voting ? null : () => _vote(option),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Tx.accent,
                      side: BorderSide(color: Tx.alpha(Tx.purple500, .5)),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                    ),
                    child: Text(option.label, textAlign: TextAlign.center, style: Tx.body(14.5, weight: FontWeight.w600, color: Tx.accent)),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(children: [
                      Positioned.fill(child: Container(color: Tx.surface3)),
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: ((option.percent ?? 0) / 100).clamp(0.0, 1.0).toDouble(),
                          child: Container(color: Tx.alpha(Tx.purple500, poll.viewerVote == option.id ? .45 : .22)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                        child: Row(children: [
                          Expanded(child: Text(option.label, style: Tx.body(14.5, weight: FontWeight.w600))),
                          if (poll.viewerVote == option.id) ...[Icon(CupertinoIcons.checkmark_alt, size: 16, color: Tx.accent), const SizedBox(width: 6)],
                          Text('${option.percent ?? 0}%', style: Tx.body(14, weight: FontWeight.w700)),
                        ]),
                      ),
                    ]),
                  ),
          ),
        Text('${poll.total == 1 ? tr('{n} voto', {'n': '1'}) : tr('{n} votos', {'n': compact(poll.total)})} · $when',
            style: Tx.body(12.5, color: Tx.subtle)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdultConsent.instance,
      builder: (context, _) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    if (_dismissed) return _dismissedNote();
    final original = p.body.trim();
    final translation = _showTranslation && _translatedBody == original ? _translation : null;
    final body = translation?.body.trim().isNotEmpty == true ? translation!.body.trim() : original;
    final offerTranslate = original.isNotEmpty && (widget.detail || translation != null || offerTranslation(original));
    final background = p.background;
    final life = p.lifeEvent;
    final pinned = widget.showPinned && p.pinned;
    var content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (pinned)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: Row(children: [
            Icon(CupertinoIcons.pin_fill, size: 13, color: Tx.accent),
            const SizedBox(width: 5),
            Text(tr('Anclada'), style: Tx.body(12.5, weight: FontWeight.w700, color: Tx.accent)),
          ]),
        ),
      if (p.featured)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: Row(children: [
            const Icon(CupertinoIcons.star_fill, size: 13, color: Color(0xFFFBBF24)),
            const SizedBox(width: 5),
            Text(tr('Destacado'), style: Tx.body(12.5, weight: FontWeight.w700, color: const Color(0xFFFBBF24))),
          ]),
        ),
      _header(),
      if (p.listing != null) _listingBanner(p.listing!),
      if (_needsAdultGate && p.media.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: ContentGate(
            adult: true,
            explicit: p.adultLabel == 'explicit',
            onRevealAdult: () async {
              setState(() => _adultRevealed = true);
              await AdultConsent.instance.accept(p.user.id);
            },
            child: Container(height: 160, width: double.infinity, color: Tx.surface3),
          ),
        )
      else ...[
      if (life != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
            decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: Tx.brand),
                child: Icon(lifeEventIcon(life.key), color: Colors.white, size: 26),
              ),
              const SizedBox(height: 10),
              Text(life.label, style: Tx.display(18), textAlign: TextAlign.center),
            ]),
          ),
        ),
      if (body.isNotEmpty && background != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 200),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            decoration: BoxDecoration(
              gradient: Tx.storyBackground(background),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(55), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: RadialGradient(
                        center: const Alignment(0.15, -0.35),
                        radius: 1.15,
                        colors: [Colors.white.withAlpha(40), Colors.transparent],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    widget.detail
                        ? RichBody(body, style: Tx.display(21, color: Colors.white, height: 1.35), textAlign: TextAlign.center)
                        : ExpandableRichBody(
                            body,
                            collapsedLines: 12,
                            style: Tx.display(21, color: Colors.white, height: 1.35),
                            textAlign: TextAlign.center,
                            linkColor: Colors.white,
                          ),
                    if (offerTranslate) ...[const SizedBox(height: 8), _translationLink(original, onColor: true)],
                  ]),
                ),
              ],
            ),
          ),
        )
      else if ((YouTubeCard.extractId(body) != null ? YouTubeCard.stripUrl(body) : body).isNotEmpty && !_lyricsFromBody)
        _textBody(body, original, offerTranslate),
      if (p.gif != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 10, 16, 0),
          child: GifView(
            gif: p.gif!,
            maxWidth: p.gif!.isSticker ? 148 : 280,
            maxHeight: p.gif!.isSticker ? 148 : 280,
          ),
        ),
      if (YouTubeCard.extractId(body) case final ytId?)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: YouTubeCard(videoId: ytId),
        ),
      if (p.event != null)
        Padding(padding: const EdgeInsets.fromLTRB(60, 12, 16, 0), child: EventCard(event: p.event!)),
      if (_autoSong != null && p.media.isNotEmpty) PostMusicChip(song: _autoSong!, soundKey: _soundKey),
      if (_autoSong != null && p.media.isEmpty)
        PostMusicDeck(song: _autoSong!, soundKey: _soundKey, lyrics: _lyrics),
      if (_autoSong != null && p.media.isNotEmpty && _autoSong!.lyrics.trim().isNotEmpty)
        PostMusicDeck(song: _autoSong!, soundKey: _soundKey, lyrics: _autoSong!.lyrics),
      if (p.media.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 10, 16, 0),
          child: Stack(alignment: Alignment.center, children: [
            ContentGate(
              exclusive: p.locked,
              adult: _needsAdultGate,
              explicit: p.adultLabel == 'explicit',
              onSubscribe: p.locked ? _subscribeExclusive : null,
              onRevealAdult: () async {
                setState(() => _adultRevealed = true);
                await AdultConsent.instance.accept(p.user.id);
              },
              child: MediaGallery(
                media: p.media,
                radius: 18,
                maxHeight: MediaGallery.feedMaxHeight,
                onImageTap: (p.locked || _needsAdultGate) ? null : _openViewer,
                onDoubleTap: (p.locked || _needsAdultGate) ? null : () => _like(fromDoubleTap: true),
                autoplay: !widget.detail && !p.locked && !_needsAdultGate && !(p.spoiler && !_spoilerOpen),
                onVideoTap: (p.locked || _needsAdultGate) ? null : () => openReels(context, start: p),
              ),
            ),
            if (!p.locked && !_needsAdultGate) IgnorePointer(child: _BigHeart(controller: _heart)),
          ]),
        ),
      if (p.poll != null) _poll(p.poll!),
      if (p.media.isEmpty && YouTubeCard.extractId(body) == null && p.shared == null)
        if (LinkPreviewCard.firstUrl(body) case final link?)
          Padding(padding: const EdgeInsets.fromLTRB(60, 12, 16, 0), child: LinkPreviewCard(url: link)),
      if (p.shared != null)
        Padding(padding: const EdgeInsets.fromLTRB(60, 12, 16, 0), child: _SharedEmbed(post: p.shared!))
      else if (p.sharedUnavailable)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(16), border: Border.all(color: Tx.border)),
            child: Row(children: [
              Icon(CupertinoIcons.eye_slash, color: Tx.subtle, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(tr('Esta publicación ya no está disponible.'), style: Tx.body(14, color: Tx.subtle))),
            ]),
          ),
        ),
      if (p.live != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openLiveSession(context, p.live!.id, title: p.live!.title ?? p.body, video: true),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFE11D48), Color(0xFFF97316)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Avatar(user: p.user, size: 36, liveRing: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('EN VIVO'), style: Tx.body(12, weight: FontWeight.w800, color: Colors.white)),
                        Text(
                          p.live!.title?.trim().isNotEmpty == true ? p.live!.title! : tr('Entra a la transmisión'),
                          style: Tx.body(13.5, weight: FontWeight.w600, color: Colors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ]),
                    ),
                    Icon(CupertinoIcons.play_fill, color: Colors.white.withValues(alpha: 0.95), size: 22),
                  ]),
                ),
              ),
            ),
          ),
        ),
      if (p.xmas != null) _xmasBanner(p.xmas!),
      ],
      _actions(),
    ]);

    final hideSpoiler = p.spoiler && !_spoilerOpen && !p.locked && !_needsAdultGate;
    if (hideSpoiler) {
      final kids = content.children;
      var start = (p.featured ? 1 : 0) + (pinned ? 1 : 0);
      start += 1; // cabecera visible; el texto y la imagen quedan en partículas
      content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ...kids.take(start),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: ParticleReveal(
            key: ValueKey('particles-${p.id}'),
            revision: (p.id, body, p.media.length, Tx.isDark),
            fallbackText: body,
            fallbackImages: [
              for (final m in p.media)
                if (!m.isVideo) m.url else if ((m.posterUrl ?? '').isNotEmpty) m.posterUrl!,
            ],
            onReveal: () => setState(() => _spoilerOpen = true),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: kids.sublist(start, kids.length - 1)),
          ),
        ),
        kids.last,
      ]);
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Tx.borderStrong, width: 1)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.detail ? null : () => openPost(context, p.id, post: p),
          onDoubleTap: p.media.isEmpty ? () => _like(fromDoubleTap: true) : null,
          child: Stack(alignment: Alignment.center, children: [
            content,
            if (p.media.isEmpty) IgnorePointer(child: _BigHeart(controller: _heart)),
          ]),
        ),
      ),
    );
  }

  /// Publicación de REGALOS DE NAVIDAD: tarjeta festiva que abre el árbol 3D del autor.
  Widget _xmasBanner(PostXmas x) {
    final own = p.isAuthor;
    final give = !own && x.status == 'active';
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 12, 16, 0),
      child: XmasPostBanner(
        giftsCount: x.giftsCount,
        cta: own ? tr('Ver mi árbol') : (give ? tr('Dejar un regalo') : tr('Ver el árbol')),
        ctaIcon: give ? CupertinoIcons.gift_fill : null,
        onTap: () => openXmasTree(context, treeId: x.treeId),
      ),
    );
  }

  bool get _lyricsFromBody {
    final song = _autoSong;
    if (song == null || p.media.isNotEmpty || song.lyrics.trim().isNotEmpty) return false;
    final lines = p.body.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty);
    return lines.length >= 3;
  }

  String get _lyrics {
    final song = _autoSong;
    if (song == null) return '';
    if (song.lyrics.trim().isNotEmpty) return song.lyrics;
    return _lyricsFromBody ? p.body : '';
  }

  Widget _textBody(String body, String original, bool offerTranslate) {
    final text = YouTubeCard.extractId(body) != null ? YouTubeCard.stripUrl(body) : body;
    final hidden = p.spoiler && !_spoilerOpen && !p.locked && !_needsAdultGate;
    final note = p.media.isEmpty && p.gif == null && p.poll == null && p.shared == null && _autoSong == null && text.length <= 220;
    final style = Tx.body(p.isThread || p.temporary ? 16.5 : 15.5, color: Tx.text, height: 1.45);
    final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      widget.detail
          ? RichBody(text, style: style)
          : ExpandableRichBody(
              text,
              collapsedLines: p.isThread ? 14 : 10,
              style: style,
            ),
      if (offerTranslate) _translationLink(original),
    ]);
    if (!hidden && p.temporary) return PostNoteBubble(temporary: true, child: content);
    if (!hidden && note) return PostNoteBubble(child: content);
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 8, 16, 0),
      child: content,
    );
  }

  Widget _header() {
    final community = p.community;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _AvatarFollow(post: p, busy: _followBusy, onFollow: _followFromAvatar),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openProfile(context, p.user.username),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _PostTitleLine(
                name: NameLine(user: p.user, size: 15),
                community: community == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: GestureDetector(
                          onTap: () => openCommunity(context, community.slug),
                          child: TxEmojiText(
                            '> ${community.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Tx.body(13.5, weight: FontWeight.w700, color: Tx.accent),
                          ),
                        ),
                      ),
                meta: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: community == null ? timeAgo(p.createdAt) : '· ${timeAgo(p.createdAt)}'),
                      if (p.isEdited) TextSpan(text: ' · ${tr('editado')}', style: Tx.body(12, color: Tx.subtle)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body(13, color: Tx.subtle),
                  ),
                ),
              ),
              if (p.user.username.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text('@${p.user.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: Tx.subtle)),
                ),
              if (p.place != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: GestureDetector(
                    onTap: p.place!.lat == null
                        ? null
                        : () => openUrl(context,
                            'https://www.openstreetmap.org/?mlat=${p.place!.lat}&mlon=${p.place!.lng}#map=13/${p.place!.lat}/${p.place!.lng}'),
                    child: Row(children: [
                      Icon(CupertinoIcons.location_solid, size: 12, color: Tx.muted),
                      const SizedBox(width: 3),
                      Flexible(child: TxEmojiText(p.place!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted))),
                    ]),
                  ),
                ),
              if (p.visibility != 'public' && community == null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    switch (p.visibility) {
                      'private' => CupertinoIcons.lock_fill,
                      'subscribers' => CupertinoIcons.star_circle_fill,
                      _ => CupertinoIcons.person_2_fill,
                    },
                    size: 12,
                    color: p.visibility == 'subscribers' ? Tx.warning : Tx.subtle,
                  ),
                ),
            ]),
          ),
        ),
        if (p.isAdult)
          Tooltip(
            message: p.adultLabel == 'explicit'
                ? tr('Contenido explícito: no se muestra a menores de edad')
                : tr('Contenido para adultos: no se muestra a menores de edad'),
            triggerMode: TooltipTriggerMode.tap,
            child: Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: Tx.danger)),
              child: Text(p.adultLabel == 'explicit' ? tr('Explícito') : '+18', style: Tx.body(11, weight: FontWeight.w800, color: Tx.danger)),
            ),
          ),
        if (p.isThread) _Tag(label: tr('Hilo'), icon: CupertinoIcons.text_quote),
        if (p.visibility == 'subscribers' && community == null) _Tag(label: tr('Exclusiva'), icon: CupertinoIcons.star_circle_fill),
        IconButton(
          onPressed: _menu,
          icon: TxIcon(TxGlyph.more, color: Tx.muted, size: 22),
          visualDensity: VisualDensity.compact,
        ),
      ]),
    );
  }

  String _temporaryLeft() {
    if (p.archived || p.expiresAt == null) return tr('Archivada');
    final left = p.expiresAt!.difference(DateTime.now());
    if (left.isNegative) return tr('Archivada');
    if (left.inHours < 1) return tr('Quedan {n} min', {'n': '${math.max(1, left.inMinutes)}'});
    return tr('Quedan {n} h', {'n': '${left.inHours}'});
  }

  Widget _actions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(52, 8, 10, 12),
      child: Row(children: [
        _Action(
          glyph: TxGlyph.heart,
          color: p.liked ? Tx.like : Tx.muted,
          label: p.likes > 0 ? compact(p.likes) : '',
          onTap: _like,
          pop: p.liked,
        ),
        _Action(
          glyph: TxGlyph.comment,
          label: p.comments > 0 ? compact(p.comments) : '',
          onTap: widget.onComment ?? () => openPost(context, p.id, post: p, comment: true),
        ),
        if (!p.temporary) _Action(glyph: TxGlyph.repost, label: p.shares > 0 ? compact(p.shares) : '', onTap: _share),
        if (p.temporary) ...[
          const SizedBox(width: 4),
          const TemporaryPostIcon(size: 23),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _temporaryLeft(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tx.body(14, weight: FontWeight.w500, color: Tx.muted),
            ),
          ),
        ] else
          const Spacer(),
        if (p.views != null)
          Tooltip(
            message: tr('Visualizaciones · solo tú lo ves'),
            triggerMode: TooltipTriggerMode.tap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(children: [
                Icon(CupertinoIcons.eye, size: 20, color: Tx.muted),
                const SizedBox(width: 5),
                Text(compact(p.views!), style: Tx.body(13.5, weight: FontWeight.w600, color: Tx.muted)),
              ]),
            ),
          ),
        if (!p.isAuthor)
          Semantics(
            label: tr('Enviar un regalo'),
            button: true,
            child: _Action(glyph: TxGlyph.gift, label: '', onTap: () => sendGift(context, p.user, where: 'post', refId: p.id)),
          ),
        _Action(
          glyph: TxGlyph.bookmark,
          color: p.saved ? Tx.accentSoft : Tx.muted,
          label: '',
          onTap: _save,
          pop: p.saved,
        ),
      ]),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 130),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(10), border: Border.all(color: Tx.alpha(Tx.purple500, .3))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: Tx.accent),
        const SizedBox(width: 4),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(11.5, weight: FontWeight.w600, color: Tx.accent))),
      ]),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.glyph, required this.label, required this.onTap, Color? color, this.pop = false}) : _color = color;

  final TxGlyph glyph;
  final String label;
  final VoidCallback onTap;
  final Color? _color;
  Color get color => _color ?? Tx.muted;
  final bool pop;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassPress(
      compress: true,
      child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(children: [
          TweenAnimationBuilder<double>(
            key: ValueKey('${glyph.name}$pop'),
            tween: Tween(begin: pop ? .72 : 1, end: 1),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutBack,
            builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
            child: TxIcon(glyph, size: 22, color: color, filled: pop, stroke: 1.9),
          ),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 6),
            TxCounter(label, style: Tx.body(13.5, weight: FontWeight.w600, color: color == Tx.muted ? Tx.muted : color)),
          ],
        ]),
      ),
      ),
    );
  }
}

class _BigHeart extends StatelessWidget {
  const _BigHeart({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        final t = controller.value;
        if (t == 0 || t == 1) return const SizedBox.shrink();
        final scale = t < .3 ? Curves.easeOutBack.transform(t / .3) * 1.1 : 1.1 - (t - .3) * .2;
        final opacity = t < .7 ? 1.0 : 1 - (t - .7) / .3;
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0).toDouble(),
          child: Transform.scale(
            scale: scale,
            child: const TxIcon(
              TxGlyph.heart,
              size: 96,
              filled: true,
              stroke: 1.2,
              gradient: LinearGradient(colors: [Color(0xFFF43F5E), Color(0xFFEC4899), Tx.purple500]),
            ),
          ),
        );
      },
    );
  }
}

class _SharedEmbed extends StatelessWidget {
  const _SharedEmbed({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => openPost(context, post.id, post: post),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.borderStrong)),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(user: post.user, size: 26),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _PostTitleLine(
                  name: NameLine(user: post.user, size: 13.5),
                  community: post.community == null
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: GestureDetector(
                            onTap: () => openCommunity(context, post.community!.slug),
                            child: TxEmojiText('> ${post.community!.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Tx.body(12.5, weight: FontWeight.w700, color: Tx.accent)),
                          ),
                        ),
                  meta: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '· ${timeAgo(post.createdAt)}${post.isEdited ? ' · ${tr('editado')}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tx.body(12, color: Tx.subtle),
                    ),
                  ),
                ),
                if (post.user.username.isNotEmpty)
                  Text('@${post.user.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, color: Tx.subtle)),
              ]),
            ),
          ]),
          if (post.body.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            ExpandableRichBody(post.body.trim(), collapsedLines: 6, style: Tx.body(14.5, height: 1.4)),
          ],
          if (post.media.isNotEmpty) ...[
            const SizedBox(height: 10),
            MediaGallery(
              media: post.media,
              radius: 14,
              maxHeight: MediaGallery.sharedMaxHeight,
              onVideoTap: () => openReels(context, start: post),
              onImageTap: (i) => pushFade(context, PostMediaViewer(post: post, initial: i)),
            ),
          ],
          if (post.song != null && !post.hasVideo) ...[
            const SizedBox(height: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openSong(context, post.song!.id, song: post.song),
              child: Row(children: [
                Icon(CupertinoIcons.music_note, size: 13, color: Tx.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('${post.song!.title} · ${post.song!.artistLine}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted)),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

class _AvatarFollow extends StatelessWidget {
  const _AvatarFollow({required this.post, required this.busy, required this.onFollow});

  final Post post;
  final bool busy;
  final VoidCallback onFollow;

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me;
    final rel = post.user.relation;
    final show = me != null && me.id != post.user.id && !(rel?.following ?? false) && !(rel?.requested ?? false);
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(clipBehavior: Clip.none, children: [
        Avatar(user: post.user, size: 36, onTap: () => openProfile(context, post.user.username)),
        if (show)
          Positioned(
            right: -2,
            bottom: -2,
            child: GestureDetector(
              onTap: busy ? null : onFollow,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Tx.isDark ? Colors.white : Tx.text,
                  shape: BoxShape.circle,
                  border: Border.all(color: Tx.bg, width: 2),
                ),
                child: busy
                    ? const Padding(padding: EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 1.4))
                    : Icon(CupertinoIcons.plus, size: 11, color: Tx.isDark ? Colors.black : Colors.white),
              ),
            ),
          ),
      ]),
    );
  }
}

String visibilityLabel(String v) => visibilities[v] ?? v;

/// Nombre > Comunidad · hora · editado. El nombre y la comunidad se reparten el espacio disponible.
class _PostTitleLine extends MultiChildRenderObjectWidget {
  _PostTitleLine({required Widget name, Widget? community, required Widget meta})
      : super(children: [name, if (community != null) community, meta]);

  @override
  _RenderPostTitleLine createRenderObject(BuildContext context) =>
      _RenderPostTitleLine(Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderPostTitleLine renderObject) {
    renderObject.textDirection = Directionality.of(context);
  }
}

class _PostTitleParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderPostTitleLine extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _PostTitleParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _PostTitleParentData> {
  _RenderPostTitleLine(this._textDirection);

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PostTitleParentData) child.parentData = _PostTitleParentData();
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      getChildrenAsList().fold(0.0, (sum, c) => sum + c.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      getChildrenAsList().fold(0.0, (sum, c) => sum + c.getMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) =>
      getChildrenAsList().fold(0.0, (h, c) => math.max(h, c.getMinIntrinsicHeight(width)));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      getChildrenAsList().fold(0.0, (h, c) => math.max(h, c.getMaxIntrinsicHeight(width)));

  @override
  void performLayout() {
    final children = getChildrenAsList();
    final maxWidth = constraints.maxWidth;
    final name = children.first;
    final meta = children.last;
    final community = children.length > 2 ? children[1] : null;

    final metaMax = maxWidth.isFinite ? maxWidth * .6 : double.infinity;
    meta.layout(BoxConstraints(maxWidth: metaMax), parentUsesSize: true);
    final remaining = maxWidth.isFinite ? math.max(0.0, maxWidth - meta.size.width) : double.infinity;

    if (community == null) {
      name.layout(BoxConstraints(maxWidth: remaining), parentUsesSize: true);
    } else {
      final nameWanted = name.getMaxIntrinsicWidth(double.infinity);
      final communityWanted = community.getMaxIntrinsicWidth(double.infinity);
      var nameWidth = nameWanted;
      var communityWidth = communityWanted;
      if (nameWanted + communityWanted > remaining) {
        final half = remaining / 2;
        if (nameWanted <= half) {
          communityWidth = remaining - nameWanted;
        } else if (communityWanted <= half) {
          nameWidth = remaining - communityWanted;
        } else {
          nameWidth = half;
          communityWidth = half;
        }
      }
      name.layout(BoxConstraints(maxWidth: nameWidth), parentUsesSize: true);
      community.layout(BoxConstraints(maxWidth: communityWidth), parentUsesSize: true);
    }

    var width = 0.0;
    var height = 0.0;
    for (final c in children) {
      width += c.size.width;
      height = math.max(height, c.size.height);
    }
    size = constraints.constrain(Size(width, height));
    var x = 0.0;
    for (final c in children) {
      final data = c.parentData! as _PostTitleParentData;
      final left = _textDirection == TextDirection.rtl ? size.width - x - c.size.width : x;
      data.offset = Offset(left, (size.height - c.size.height) / 2);
      x += c.size.width;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
