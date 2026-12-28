import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/appearance.dart';
import '../core/device.dart';
import '../core/format.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/routes.dart';
import '../core/signals.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../screens/messages/send_post_screen.dart';
import '../screens/reels/reel_comments.dart';
import 'common.dart';
import 'emoji_text.dart';
import 'liquid_glass.dart';
import 'media.dart';
import 'report_sheet.dart';
import 'rich_body.dart';
import 'share_sheet.dart';
import 'story_layers.dart' show filtered;
import 'tx_motion.dart';

/// Visor de imágenes de una publicación: autor, texto, me gusta, comentarios, compartir y el menú de la publicación.
class PostMediaViewer extends StatefulWidget {
  const PostMediaViewer({
    super.key,
    required this.post,
    this.initial = 0,
    this.actions,
    this.onLike,
    this.onShare,
    this.onChanged,
    this.changes,
    this.current,
  });

  final Post post;
  final int initial;

  /// Opciones del menú de la publicación.
  final List<SheetAction> Function()? actions;
  final Future<void> Function()? onLike;
  final Future<void> Function()? onShare;

  /// Avisa a la tarjeta del feed de que la publicación cambió.
  final VoidCallback? onChanged;

  /// Cambios hechos desde la tarjeta.
  final Listenable? changes;

  /// Versión vigente de la publicación en la tarjeta.
  final Post Function()? current;

  @override
  State<PostMediaViewer> createState() => _PostMediaViewerState();
}

class _PostMediaViewerState extends State<PostMediaViewer> {
  late final List<Media> _media = widget.post.media.where((m) => !m.isVideo).toList();
  late final PageController _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  double _drag = 0;
  bool _zoomed = false;
  int _pointers = 0;
  bool _chrome = true;
  bool _expanded = false;
  bool _saving = false;
  bool _likeBusy = false;

  Post get p => widget.current?.call() ?? widget.post;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.primaryFocus?.unfocus();
    widget.changes?.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.changes?.removeListener(_refresh);
    _page.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _changed() {
    widget.onChanged?.call();
    _refresh();
  }

  void _pointer(int delta) {
    final before = _pointers > 1;
    _pointers = (_pointers + delta).clamp(0, 10);
    if (before != _pointers > 1) setState(() {});
  }

  void _dragEnd(double velocity) {
    if (_drag.abs() > 120 || velocity.abs() > 900) {
      Navigator.pop(context);
    } else if (_drag != 0) {
      setState(() => _drag = 0);
    }
  }

  Future<void> _like() async {
    final custom = widget.onLike;
    if (custom != null) {
      final job = custom();
      _refresh();
      await job;
      _refresh();
      return;
    }
    if (_likeBusy) return;
    _likeBusy = true;
    final post = p;
    final was = post.liked;
    TxHaptic.like();
    post.liked = !was;
    post.likes += was ? -1 : 1;
    _changed();
    try {
      final res = was ? await api.delete('posts/${post.id}/like') : await api.post('posts/${post.id}/like');
      post.liked = asBool(res.map['liked']);
      post.likes = asInt(res.map['count'], post.likes);
    } catch (e) {
      post.liked = was;
      post.likes += was ? 1 : -1;
      if (mounted) toastError(context, e);
    }
    _likeBusy = false;
    _changed();
  }

  Future<void> _comment() async {
    await showReelComments(context, p, onChanged: _changed);
    _changed();
  }

  Future<void> _share() async {
    final custom = widget.onShare;
    if (custom != null) {
      await custom();
      _refresh();
      return;
    }
    final post = p;
    final text = plainText(post.body.trim());
    await showShareSheet(
      context,
      url: post.webUrl,
      imageUrl: _media.isEmpty ? shareImageForPost(post) : _media[_index].url,
      title: text.isEmpty
          ? tr('{name} en TREVIX', {'name': post.user.displayName})
          : tr('{name} en TREVIX: {text}', {'name': post.user.displayName, 'text': text.length > 120 ? '${text.substring(0, 119)}…' : text}),
      onShared: () {
        Signals.share(post);
        post.shares += 1;
        _changed();
      },
      extra: [
        SheetAction(tr('Enviar por mensaje'), CupertinoIcons.paperplane, () async {
          await openSendPost(context, post);
          post.shares += 1;
          _changed();
        }),
        if (post.visibility != 'subscribers')
          SheetAction(tr('Compartir en TREVIX'), CupertinoIcons.arrow_2_squarepath, () async {
            final created = await openComposer(context, share: post);
            if (created != null) {
              post.shares += 1;
              _changed();
            }
          }),
      ],
    );
  }

  Future<void> _save() async {
    if (_saving || _media.isEmpty) return;
    setState(() => _saving = true);
    try {
      await DeviceAccess.saveImage(_media[_index].url);
      if (mounted) toast(context, tr('Imagen guardada en Fotos.'));
    } on DeviceException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, tr('No se pudo guardar la imagen.'), error: true);
    }
    if (mounted) setState(() => _saving = false);
  }

  List<SheetAction> _fallbackActions() {
    final post = p;
    return [
      SheetAction(tr('Copiar enlace'), CupertinoIcons.link, () {
        Clipboard.setData(ClipboardData(text: post.webUrl));
        toast(context, tr('Enlace copiado.'));
      }),
      if (!post.isAuthor) ...[
        SheetAction(tr('Ver perfil de @{username}', {'username': post.user.username}), CupertinoIcons.person, () => openProfile(context, post.user.username)),
        SheetAction(tr('Reportar'), CupertinoIcons.flag, () => showReportSheet(context, 'post', post.id), destructive: true),
      ],
    ];
  }

  void _menu() {
    final actions = widget.actions?.call() ?? _fallbackActions();
    actionSheet(context, [
      SheetAction(tr('Guardar imagen'), CupertinoIcons.arrow_down_to_line, _save),
      ...actions,
    ]);
  }

  Widget _round(Widget icon, String label, VoidCallback onTap) {
    final child = SizedBox(width: 40, height: 40, child: Center(child: icon));
    return Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Appearance.instance.liquidGlass
            ? LiquidGlassPane(borderRadius: BorderRadius.circular(20), sigma: 8, child: child)
            : DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(110)), child: child),
      ),
    );
  }

  Widget _action(TxGlyph glyph, String label, VoidCallback onTap, {bool on = false}) {
    final color = on ? Tx.like : Colors.white;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedScale(
              scale: on ? 1.12 : 1,
              duration: TxMotion.of(context),
              curve: Curves.easeOutBack,
              child: TxIcon(glyph, size: 21, color: color, filled: on, stroke: 1.9),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(13.5, weight: FontWeight.w600, color: color)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _top() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withAlpha(150), Colors.transparent]),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Row(children: [
            _round(const Icon(CupertinoIcons.xmark, color: Colors.white, size: 20), tr('Cerrar'), () => Navigator.pop(context)),
            Expanded(
              child: Center(
                child: _media.length > 1
                    ? TxCounter(tr('{index} de {count}', {'index': _index + 1, 'count': _media.length}),
                        style: TxDark.body(14, weight: FontWeight.w600, color: Colors.white))
                    : const SizedBox.shrink(),
              ),
            ),
            _round(
              _saving
                  ? const CupertinoActivityIndicator(color: Colors.white)
                  : const TxIcon(TxGlyph.more, color: Colors.white, size: 22),
              tr('Más opciones'),
              _menu,
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bottom() {
    final post = p;
    final body = post.body.trim();
    final counts = <String>[
      if (post.comments > 0) post.comments == 1 ? tr('1 comentario') : tr('{n} comentarios', {'n': compact(post.comments)}),
      if (post.shares > 0 && !post.temporary) post.shares == 1 ? tr('1 vez compartida') : tr('{n} veces compartida', {'n': compact(post.shares)}),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withAlpha(170), Colors.black.withAlpha(220)],
          stops: const [0, .3, 1],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 36, 14, 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openProfile(context, post.user.username),
              child: Row(children: [
                Avatar(user: post.user, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: TxEmojiText(post.user.displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TxDark.body(15, weight: FontWeight.w700, color: Colors.white)),
                      ),
                      if (post.user.isVerified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 14)],
                    ]),
                    Text(timeAgo(post.createdAt), style: TxDark.body(12.5, color: Colors.white70)),
                  ]),
                ),
              ]),
            ),
            if (body.isNotEmpty)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .32),
                    child: SingleChildScrollView(
                      physics: _expanded ? const BouncingScrollPhysics() : const NeverScrollableScrollPhysics(),
                      child: SizedBox(
                        width: double.infinity,
                        child: RichBody(
                          body,
                          maxLines: _expanded ? null : 2,
                          linkColor: Colors.white,
                          style: TxDark.body(14.5, color: Colors.white, height: 1.4),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Row(children: [
              const TxIcon(TxGlyph.heart, size: 15, color: Tx.like, filled: true, stroke: 1.8),
              const SizedBox(width: 5),
              TxCounter(compact(post.likes), style: TxDark.body(13, weight: FontWeight.w600, color: Colors.white)),
              const Spacer(),
              if (counts.isNotEmpty)
                Flexible(
                  flex: 4,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(counts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(13, color: Colors.white70)),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            Divider(height: 1, color: Colors.white.withAlpha(40)),
            Row(children: [
              _action(TxGlyph.heart, tr('Me gusta'), _like, on: post.liked),
              _action(TxGlyph.comment, tr('Comentar'), _comment),
              if (!post.temporary) _action(TxGlyph.repost, tr('Compartir'), _share),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final opacity = (1 - (_drag.abs() / 400)).clamp(0.3, 1.0).toDouble();
    final visible = _chrome && _drag == 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Tx.immersive,
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: TxDark.scope(
          context,
          Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: Colors.black.withAlpha((opacity * 255).round()),
            body: SizedBox.expand(
              child: Stack(children: [
                Positioned.fill(
                  child: Listener(
                    onPointerDown: (_) => _pointer(1),
                    onPointerUp: (_) => _pointer(-1),
                    onPointerCancel: (_) => _pointer(-1),
                    child: Transform.translate(
                      offset: Offset(0, _drag),
                      child: PageView.builder(
                        controller: _page,
                        physics: _zoomed || _pointers > 1 ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                        itemCount: _media.length,
                        onPageChanged: (i) => setState(() {
                          _index = i;
                          _zoomed = false;
                        }),
                        itemBuilder: (_, i) => filtered(
                          _media[i].filter,
                          ZoomImage(
                            image: CachedNetworkImageProvider(_media[i].url),
                            onTap: () => setState(() => _chrome = !_chrome),
                            onZoom: (zoomed) => setState(() {
                              _zoomed = zoomed;
                              _drag = 0;
                            }),
                            onDrag: (dy) => setState(() => _drag += dy),
                            onDragEnd: _dragEnd,
                            onDragCancel: () => setState(() => _drag = 0),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !visible,
                    child: AnimatedOpacity(
                      opacity: visible ? 1 : 0,
                      duration: TxMotion.of(context),
                      curve: TxMotion.curve,
                      child: Column(children: [_top(), const Spacer(), _bottom()]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
