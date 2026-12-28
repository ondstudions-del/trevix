import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/audio.dart';
import '../../core/chat_media.dart';
import '../../core/device.dart';
import '../../core/e2ee.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/network.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/media.dart' show FittedVideo, releaseVideo;
import '../../widgets/rich_body.dart';
import '../../widgets/tx_motion.dart';
import 'chat_video.dart';

/// Posición tras saltar [seconds] segundos, dentro de los límites del video.
Duration chatVideoSeek(Duration position, Duration duration, int seconds) {
  final next = position + Duration(seconds: seconds);
  if (next < Duration.zero) return Duration.zero;
  if (duration > Duration.zero && next > duration) return duration;
  return next;
}

/// Un video propio se puede editar si ya se envió, no es reenviado y no es de una sola vista.
bool canEditChatVideo(Message m) =>
    m.isMine && m.id > 0 && !m.pending && !m.failed && !m.forwarded && m.hasVideo && m.context != 'auto_reply';

const chatVideoSpeeds = <double>[.5, .75, 1, 1.25, 1.5, 2];

String chatVideoSpeedLabel(double s) => '${s == s.roundToDouble() ? s.round() : s}x';

/// Videos de un chat, del más reciente al más antiguo.
class ChatVideoGallery {
  ChatVideoGallery(Iterable<Message> messages, Message current, {this.olderThan}) {
    final byId = <int, Message>{for (final m in messages) if (m.id > 0 && m.hasVideo && !m.pending) m.id: m};
    byId[current.id] = current;
    items.addAll(byId.values.toList()..sort((a, b) => b.id.compareTo(a.id)));
    index = indexOf(current.id);
  }

  final items = <Message>[];
  late int index;

  /// Pide los anteriores a este id; null cuando no hay más.
  int? olderThan;

  Message get current => items[index.clamp(0, items.length - 1)];

  int indexOf(int id) => items.indexWhere((m) => m.id == id);

  /// Número en orden cronológico: el más antiguo conocido es el 1.
  int get number => items.length - index;

  bool moveTo(int next) {
    if (next < 0 || next >= items.length || next == index) return false;
    index = next;
    return true;
  }

  /// Añade videos más antiguos sin mover el que se está viendo.
  int addOlder(Iterable<Message> older) {
    final last = items.last.id;
    final fresh = {for (final m in older) if (m.id > 0 && m.id < last && m.hasVideo) m.id: m}.values.toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    items.addAll(fresh);
    return fresh.length;
  }
}

/// Acciones del chat abierto que el visor puede ejecutar.
class ChatVideoHost {
  const ChatVideoHost({
    required this.nameOf,
    required this.allowSave,
    this.onReply,
    this.onForward,
    this.canForward,
    this.onEdit,
  });

  final String Function(Message m) nameOf;
  final bool allowSave;
  final void Function(Message m)? onReply;
  final void Function(Message m)? onForward;
  final bool Function(Message m)? canForward;

  /// Edita el video y devuelve el mensaje actualizado.
  final Future<Message?> Function(BuildContext context, Message m)? onEdit;

  static final _open = <int, ChatVideoHost>{};

  static void attach(int conversationId, ChatVideoHost host) => _open[conversationId] = host;

  static void detach(int conversationId, ChatVideoHost host) {
    if (identical(_open[conversationId], host)) _open.remove(conversationId);
  }

  static ChatVideoHost? of(int conversationId) => _open[conversationId];
}

/// Muestra una espera mientras se prepara o se sube un video.
Future<T> chatVideoTask<T>(BuildContext context, String label, Future<T> Function(ValueChanged<double> progress) task) async {
  final progress = ValueNotifier<double?>(null);
  final nav = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: TxDark.surface2,
          borderRadius: BorderRadius.circular(Tx.radiusLg),
          child: SizedBox(
            width: 260,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: ValueListenableBuilder<double?>(
                valueListenable: progress,
                builder: (_, p, __) => Column(mainAxisSize: MainAxisSize.min, children: [
                  if (p == null) const CupertinoActivityIndicator(color: Colors.white, radius: 13),
                  if (p == null) const SizedBox(height: 14),
                  Text(p == null ? label : '$label ${(p * 100).clamp(0, 99).round()}%',
                      textAlign: TextAlign.center, style: TxDark.body(14.5, weight: FontWeight.w600, color: Colors.white)),
                  if (p != null) ...[
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: p.clamp(0.02, 1.0), minHeight: 4, color: Tx.accent, backgroundColor: TxDark.surface4),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  unawaited(nav.push(route));
  try {
    return await task((p) {
      final prev = progress.value;
      if (prev == null || (p - prev).abs() >= .02) progress.value = p;
    });
  } finally {
    if (route.isActive) nav.removeRoute(route);
  }
}

/// Abre el visor de videos. Devuelve el id del mensaje que se quiso ver en el chat.
Future<int?> openChatVideos(
  BuildContext context, {
  required ChatVideoGallery gallery,
  required ChatVideoHost host,
  Duration position = Duration.zero,
  Rect? origin,
  VoidCallback? onLeave,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  final reduced = Appearance.motionReduced(context);
  return Navigator.of(context).push<int>(PageRouteBuilder<int>(
    opaque: false,
    transitionDuration: Duration(milliseconds: reduced ? 160 : 280),
    reverseTransitionDuration: Duration(milliseconds: reduced ? 140 : 220),
    pageBuilder: (_, __, ___) => ChatVideoViewer(gallery: gallery, host: host, position: position, origin: origin, onLeave: onLeave),
    transitionsBuilder: (context, anim, _, child) => reduced ? FadeTransition(opacity: anim, child: child) : child,
  ));
}

/// Visor de los videos de un chat, al estilo Telegram.
class ChatVideoViewer extends StatefulWidget {
  const ChatVideoViewer({super.key, required this.gallery, required this.host, this.position = Duration.zero, this.origin, this.onLeave});

  final ChatVideoGallery gallery;
  final ChatVideoHost host;
  final Duration position;
  final Rect? origin;

  /// Cierra las pantallas que haya entre el visor y el chat.
  final VoidCallback? onLeave;

  @override
  State<ChatVideoViewer> createState() => _ChatVideoViewerState();
}

class _ChatVideoViewerState extends State<ChatVideoViewer> with WidgetsBindingObserver {
  ChatVideoGallery get _g => widget.gallery;
  late final PageController _page = PageController(initialPage: _g.index);
  VideoPlayerController? _c;
  int _generation = 0;
  bool _failed = false;
  bool _chrome = true;
  bool _muted = false;
  bool _full = false;
  bool _busy = false;
  bool _expanded = false;
  bool _loadingOlder = false;
  bool _closing = false;
  double _speed = 1;
  double? _scrub;
  bool _wasPlaying = false;
  Timer? _hide;
  Timer? _seekTimer;
  int _seekSide = 0;
  double _drag = 0;
  bool _dragging = false;
  bool _zoomed = false;
  int _pointers = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    songPlayer.pause();
    _load(at: widget.position);
    _maybeLoadOlder();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _c?.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _hide?.cancel();
    _seekTimer?.cancel();
    _remember();
    releaseVideo(_c);
    _c = null;
    _page.dispose();
    if (_full) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _remember() {
    final c = _c;
    if (c != null && c.value.isInitialized) ChatVideoAutoplay.instance.remember(_g.current, c.value.position);
  }

  Future<void> _load({Duration at = Duration.zero}) async {
    final gen = ++_generation;
    final old = _c;
    _c = null;
    releaseVideo(old);
    _failed = false;
    _scrub = null;
    VideoPlayerController? c;
    try {
      c = await chatVideoController(_g.current);
      if (!mounted || gen != _generation) {
        releaseVideo(c);
        return;
      }
      await c.initialize();
      if (at > Duration.zero && at < c.value.duration) await c.seekTo(at);
      await c.setVolume(_muted ? 0 : 1);
      await c.setPlaybackSpeed(_speed);
      if (!mounted || gen != _generation) {
        releaseVideo(c);
        return;
      }
      c.addListener(_tick);
      setState(() => _c = c);
      if (!_closing) await c.play();
      _scheduleHide();
    } catch (_) {
      if (c != null) {
        if (identical(_c, c)) _c = null;
        releaseVideo(c);
      }
      if (mounted && gen == _generation) setState(() => _failed = true);
    }
  }

  bool _ended = false;

  void _tick() {
    final c = _c;
    if (c == null || !mounted) return;
    final v = c.value;
    final ended = v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 200) && !v.isPlaying;
    if (ended != _ended) {
      _ended = ended;
      if (ended) setState(() => _chrome = true);
    }
  }

  void _maybeLoadOlder() {
    if (_g.index >= _g.items.length - 2) unawaited(_loadOlder());
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || _g.olderThan == null || !NetworkStatus.instance.online) return;
    _loadingOlder = true;
    final cid = _g.current.conversationId;
    try {
      var found = 0;
      for (var round = 0; round < 6 && found == 0 && _g.olderThan != null; round++) {
        final before = _g.olderThan!;
        final res = await api.get('conversations/$cid/shared', {'type': 'media', 'before': before});
        if (!mounted) return;
        final list = res.list.map(Message.fromJson).where((m) => !m.expired).toList();
        for (final m in list) {
          final cipher = m.cipher;
          if (cipher != null && m.file != null && e2ee.ready) {
            m.payload = await e2ee.open(cid, m.id, cipher.epoch, m.senderId ?? 0, cipher.ciphertext);
            if (!mounted) return;
          }
        }
        final next = asIntOrNull(res.next?['before']);
        setState(() {
          _g.olderThan = next != null && next < before ? next : null;
          found = _g.addOlder(list);
        });
        if (_g.items.last.id < (_g.olderThan ?? _g.items.last.id)) _g.olderThan = _g.items.last.id;
      }
    } catch (_) {
      // Se reintenta al volver a deslizar.
    } finally {
      _loadingOlder = false;
    }
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(milliseconds: 3500), () {
      if (!mounted || _scrub != null) return;
      if (_c?.value.isPlaying == true) setState(() => _chrome = false);
    });
  }

  void _poke() {
    if (!_chrome) setState(() => _chrome = true);
    _scheduleHide();
  }

  void _toggleChrome() {
    setState(() => _chrome = !_chrome);
    if (_chrome) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final c = _c;
    if (c == null) return;
    if (c.value.isPlaying) {
      await c.pause();
      _hide?.cancel();
      return;
    }
    if (c.value.position >= c.value.duration - const Duration(milliseconds: 250)) await c.seekTo(Duration.zero);
    await c.play();
    _scheduleHide();
  }

  void _seek(int seconds) {
    final c = _c;
    if (c == null) return;
    HapticFeedback.selectionClick();
    c.seekTo(chatVideoSeek(c.value.position, c.value.duration, seconds));
    _seekTimer?.cancel();
    setState(() => _seekSide = seconds.sign);
    _seekTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _seekSide = 0);
    });
    _scheduleHide();
  }

  void _mute() {
    setState(() => _muted = !_muted);
    _c?.setVolume(_muted ? 0 : 1);
    _poke();
  }

  Future<void> _chooseSpeed() async {
    _hide?.cancel();
    await actionSheet(context, [
      for (final s in chatVideoSpeeds)
        SheetAction(s == 1 ? '1x · ${tr('Normal')}' : chatVideoSpeedLabel(s), s == _speed ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.speedometer, () {
          if (!mounted) return;
          setState(() => _speed = s);
          _c?.setPlaybackSpeed(s);
        }),
    ], title: tr('Velocidad'), dark: true);
    if (mounted) _scheduleHide();
  }

  void _setFull(bool full) {
    setState(() {
      _full = full;
      _chrome = !full;
      _zoomed = false;
      _drag = 0;
    });
    SystemChrome.setEnabledSystemUIMode(full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    if (!full) _scheduleHide();
  }

  void _close([int? id]) {
    if (_closing) return;
    _closing = true;
    if (_full) {
      _full = false;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _remember();
    _c?.pause();
    Navigator.of(context).pop(id);
  }

  void _onPage(int i) {
    _remember();
    if (!_g.moveTo(i)) return;
    setState(() {
      _drag = 0;
      _zoomed = false;
      _expanded = false;
      _ended = false;
      _seekSide = 0;
    });
    _load();
    _maybeLoadOlder();
  }

  void _dragEnd(double velocity) {
    _dragging = false;
    if (_drag > 120 || (velocity > 900 && _drag > 0)) {
      _close();
    } else if (_drag != 0) {
      setState(() => _drag = 0);
    }
  }

  Future<void> _export(Future<void> Function(String path) action) async {
    if (_busy || !widget.host.allowSave) return;
    final m = _g.current;
    setState(() => _busy = true);
    try {
      final file = await chatVideoFile(m);
      await action(file.path);
    } on DeviceException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _save() => _export((path) async {
        await DeviceAccess.saveVideoFile(path);
        if (mounted) toast(context, tr('Video guardado en Fotos.'));
      });

  void _share() => _export((path) async {
        final box = context.findRenderObject();
        final rect = box is RenderBox && box.hasSize ? Rect.fromCenter(center: box.size.center(Offset.zero), width: 1, height: 1) : null;
        final mime = ChatMedia.mimeFor(path);
        await Share.shareXFiles([XFile(path, mimeType: mime.startsWith('video/') ? mime : 'video/mp4')], sharePositionOrigin: rect);
      });

  void _toChat(void Function(Message m) action) {
    final m = _g.current;
    final leave = widget.onLeave;
    _close();
    leave?.call();
    Future.delayed(const Duration(milliseconds: 260), () => action(m));
  }

  Future<void> _edit() async {
    final edit = widget.host.onEdit;
    if (edit == null) return;
    final m = _g.current;
    _hide?.cancel();
    await _c?.pause();
    if (!mounted) return;
    final updated = await edit(context, m);
    if (!mounted || updated == null) return;
    final i = _g.indexOf(m.id);
    if (i < 0) return;
    _g.items[i] = updated;
    if (i == _g.index) {
      setState(() {});
      _load();
    }
  }

  Future<void> _menu() async {
    final m = _g.current;
    final h = widget.host;
    final forward = h.onForward;
    final reply = h.onReply;
    _hide?.cancel();
    await actionSheet(context, [
      if (h.allowSave) SheetAction(tr('Guardar video'), CupertinoIcons.arrow_down_to_line, _save),
      SheetAction(tr('Ver en el chat'), CupertinoIcons.chat_bubble_text, () => _close(m.id)),
      if (reply != null) SheetAction(tr('Responder'), CupertinoIcons.reply, () => _toChat(reply)),
      if (forward != null && (h.canForward?.call(m) ?? true))
        SheetAction(tr('Reenviar'), CupertinoIcons.arrowshape_turn_up_right, () => _toChat(forward)),
      if (h.allowSave) SheetAction(tr('Compartir'), CupertinoIcons.share, _share),
      if (h.onEdit != null && canEditChatVideo(m)) SheetAction(tr('Editar video'), CupertinoIcons.slider_horizontal_3, _edit),
    ], dark: true);
    if (mounted && !_closing) _scheduleHide();
  }

  Widget _surface(Widget child, {double radius = 24}) {
    if (Appearance.instance.liquidGlass) {
      return LiquidGlassPane(
        borderRadius: BorderRadius.circular(radius),
        dark: true,
        sigma: 10,
        fill: Colors.black.withAlpha(92),
        child: child,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.black.withAlpha(125), borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
  }

  Widget _button(Widget icon, String label, VoidCallback? onTap, {double size = 42}) => Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          child: LiquidGlassPress(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: _surface(SizedBox.square(dimension: size, child: Center(child: icon)), radius: size / 2),
            ),
          ),
        ),
      );

  Widget _icon(IconData icon, [double size = 21]) => Icon(icon, color: Colors.white, size: size);

  Widget _top() {
    final m = _g.current;
    final total = _g.items.length;
    final where = tr('{n} de {total}', {'n': _g.number, 'total': _g.olderThan != null ? '$total+' : '$total'});
    final date = fullDate(m.createdAt);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withAlpha(170), Colors.transparent]),
      ),
      child: SafeArea(
        bottom: false,
        left: !_rotated,
        right: !_rotated,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
          child: Row(children: [
            _button(_icon(CupertinoIcons.chevron_back, 24), tr('Volver'), () => _full ? _setFull(false) : _close()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.host.nameOf(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(15.5, weight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 2),
                Text(
                  [if (date.isNotEmpty) date, if (total > 1 || _g.olderThan != null) where].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TxDark.body(12.5, color: Colors.white.withAlpha(215)),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            _button(_busy ? const CupertinoActivityIndicator(color: Colors.white) : _icon(CupertinoIcons.ellipsis, 22), tr('Más opciones'), _menu),
          ]),
        ),
      ),
    );
  }

  Widget _center() {
    final c = _c;
    if (c == null) return const SizedBox.shrink();
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      _button(_icon(CupertinoIcons.gobackward_10, 24), tr('Retroceder 10 segundos'), () {
        _seek(-10);
        _poke();
      }, size: 50),
      const SizedBox(width: 28),
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: c,
        builder: (_, v, __) {
          final done = !v.isPlaying && v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 250);
          final icon = v.isPlaying ? CupertinoIcons.pause_fill : (done ? CupertinoIcons.arrow_counterclockwise : CupertinoIcons.play_fill);
          return _button(_icon(icon, 32), v.isPlaying ? tr('Pausar') : tr('Reproducir'), () {
            if (!_chrome) setState(() => _chrome = true);
            _togglePlay();
          }, size: 68);
        },
      ),
      const SizedBox(width: 28),
      _button(_icon(CupertinoIcons.goforward_10, 24), tr('Adelantar 10 segundos'), () {
        _seek(10);
        _poke();
      }, size: 50),
    ]);
  }

  Widget _plain(Widget child, String label, VoidCallback onTap) => Tooltip(
        message: label,
        child: Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 44, minHeight: 44), child: Center(widthFactor: 1, child: child)),
          ),
        ),
      );

  Widget _bottom() {
    final c = _c;
    final caption = _g.current.text.trim();
    final time = TxDark.body(12.5, weight: FontWeight.w600, color: Colors.white);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black.withAlpha(190)]),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (caption.isNotEmpty && !_full)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() => _expanded = !_expanded);
                  _poke();
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: SingleChildScrollView(
                    physics: _expanded ? const BouncingScrollPhysics() : const NeverScrollableScrollPhysics(),
                    child: SizedBox(
                      width: double.infinity,
                      child: RichBody(caption, onlyLinks: true, maxLines: _expanded ? null : 3, linkColor: Colors.white, style: TxDark.body(15, color: Colors.white, height: 1.35)),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (c != null)
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: c,
                builder: (context, v, _) {
                  final total = v.duration.inMilliseconds;
                  final value = _scrub ?? (total > 0 ? (v.position.inMilliseconds / total).clamp(0.0, 1.0) : 0.0);
                  return Row(children: [
                    Text(clock(value * total / 1000), style: time),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          activeTrackColor: Colors.white,
                          inactiveTrackColor: Colors.white24,
                          thumbColor: Colors.white,
                          overlayColor: Colors.white24,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                        ),
                        child: Slider(
                          value: value.toDouble(),
                          onChangeStart: total <= 0
                              ? null
                              : (x) {
                                  _hide?.cancel();
                                  _wasPlaying = c.value.isPlaying;
                                  c.pause();
                                  setState(() => _scrub = x);
                                },
                          onChanged: total <= 0
                              ? null
                              : (x) {
                                  setState(() => _scrub = x);
                                  c.seekTo(Duration(milliseconds: (x * total).round()));
                                },
                          onChangeEnd: total <= 0
                              ? null
                              : (x) async {
                                  await c.seekTo(Duration(milliseconds: (x * total).round()));
                                  if (!mounted || !identical(_c, c)) return;
                                  setState(() => _scrub = null);
                                  if (_wasPlaying) await c.play();
                                  _scheduleHide();
                                },
                        ),
                      ),
                    ),
                    Text(clock(total / 1000), style: time),
                  ]);
                },
              ),
            const SizedBox(height: 6),
            Align(
              child: _surface(Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _plain(_icon(_muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_2_fill), _muted ? tr('Activar sonido') : tr('Silenciar'), _mute),
                  const SizedBox(width: 18),
                  _plain(Text(chatVideoSpeedLabel(_speed), style: TxDark.body(14, weight: FontWeight.w700, color: Colors.white)), tr('Velocidad'), _chooseSpeed),
                  const SizedBox(width: 18),
                  _plain(
                    _icon(_full ? CupertinoIcons.fullscreen_exit : CupertinoIcons.fullscreen),
                    _full ? tr('Salir de pantalla completa') : tr('Pantalla completa'),
                    () => _setFull(!_full),
                  ),
                ]),
              )),
            ),
          ]),
        ),
      ),
    );
  }

  bool get _landscape {
    final s = _c?.value.size;
    final aspect = s != null && s.width > 0 && s.height > 0 ? s.width / s.height : chatVideoAspect(_g.current);
    return aspect > 1.05;
  }

  bool _rotated = false;

  void _pointer(int delta) {
    final before = _pointers > 1;
    _pointers = (_pointers + delta).clamp(0, 10);
    if (before != _pointers > 1) setState(() {});
  }

  Widget _pageAt(int i) {
    final m = _g.items[i];
    final active = i == _g.index;
    final c = active ? _c : null;
    final content = c != null
        ? FittedVideo(controller: c)
        : Stack(fit: StackFit.expand, children: [
            Center(child: AspectRatio(aspectRatio: chatVideoAspect(m), child: ChatVideoCover(message: m, fit: BoxFit.contain))),
            if (active)
              Center(
                child: _failed
                    ? GestureDetector(
                        onTap: () {
                          setState(() => _failed = false);
                          _load();
                        },
                        child: _surface(Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(tr('No se pudo reproducir el video.'), style: TxDark.body(15, color: Colors.white)),
                            const SizedBox(height: 6),
                            Text(tr('Toca para reintentar'), style: TxDark.body(13, color: Colors.white70)),
                          ]),
                        ), radius: 18),
                      )
                    : const CupertinoActivityIndicator(color: Colors.white, radius: 14),
              ),
          ]);
    if (!active) return content;
    return _VideoStage(
      key: ValueKey('${m.mediaKey}:$_rotated'),
      onTap: _toggleChrome,
      onDoubleTap: _seek,
      onZoom: (z) => setState(() {
        _zoomed = z;
        _drag = 0;
        _dragging = false;
      }),
      onDrag: (dy) => setState(() {
        _dragging = true;
        _drag = math.max(0, _drag + dy);
      }),
      onDragEnd: _dragEnd,
      onDragCancel: () => setState(() {
        _dragging = false;
        _drag = 0;
      }),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    _rotated = _full && _landscape && screen.height > screen.width;
    final shown = _chrome && _drag == 0;
    final fade = (1 - _drag / 420).clamp(.25, 1.0).toDouble();
    final reduced = Appearance.motionReduced(context);
    final route = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;

    Widget body = Stack(fit: StackFit.expand, children: [
      Listener(
        onPointerDown: (_) => _pointer(1),
        onPointerUp: (_) => _pointer(-1),
        onPointerCancel: (_) => _pointer(-1),
        child: AnimatedContainer(
          duration: _dragging || _closing ? Duration.zero : TxMotion.of(context),
          curve: TxMotion.curve,
          transform: Matrix4.translationValues(0, _drag, 0),
          child: PageView.builder(
            controller: _page,
            reverse: true,
            physics: _zoomed || _pointers > 1 || _full ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
            itemCount: _g.items.length,
            onPageChanged: _onPage,
            itemBuilder: (_, i) => _pageAt(i),
          ),
        ),
      ),
      if (_seekSide != 0)
        IgnorePointer(
          child: Align(
            alignment: Alignment(_seekSide * .78, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(18)),
              child: Text(_seekSide < 0 ? '−10 s' : '+10 s', style: TxDark.body(14, weight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        ),
      IgnorePointer(
        ignoring: !shown,
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: TxMotion.of(context),
          curve: TxMotion.curve,
          child: ExcludeSemantics(
            excluding: !shown,
            child: LiquidGlassGroup(
              child: Stack(fit: StackFit.expand, children: [
                Center(child: _center()),
                Column(children: [_top(), const Spacer(), _bottom()]),
              ]),
            ),
          ),
        ),
      ),
    ]);
    body = RotatedBox(
      quarterTurns: _rotated ? 1 : 0,
      child: MediaQuery.removePadding(context: context, removeTop: _rotated, removeBottom: _rotated, removeLeft: _rotated, removeRight: _rotated, child: body),
    );

    final origin = widget.origin;
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _full) _setFull(false);
        if (popped) _c?.pause();
      },
      child: TxDark.scope(
        context,
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: Tx.immersive,
          child: MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: AnimatedBuilder(
              animation: route,
              child: RepaintBoundary(child: body),
              builder: (context, child) {
                final t = reduced ? 1.0 : Curves.easeOutCubic.transform(route.value.clamp(0.0, 1.0));
                var scale = 1.0;
                var offset = Offset.zero;
                if (origin != null && t < 1) {
                  final fitW = math.min(screen.width, screen.height * chatVideoAspect(_g.current));
                  final start = (origin.width / math.max(1, fitW)).clamp(.2, 1.0);
                  scale = start + (1 - start) * t;
                  offset = (origin.center - screen.center(Offset.zero)) * (1 - t);
                }
                final moved = Opacity(
                  opacity: origin != null ? (t * 3).clamp(0.0, 1.0) : t,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..translateByDouble(offset.dx, offset.dy, 0, 1)
                      ..scaleByDouble(scale, scale, 1, 1),
                    child: child,
                  ),
                );
                return Scaffold(
                  resizeToAvoidBottomInset: false,
                  backgroundColor: Colors.black.withAlpha((fade * t * 255).round()),
                  body: SizedBox.expand(child: moved),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Gestos del video: toque para controles, doble toque a los lados para saltar, pellizco y deslizar para cerrar.
class _VideoStage extends StatefulWidget {
  const _VideoStage({
    super.key,
    required this.child,
    required this.onTap,
    required this.onDoubleTap,
    required this.onZoom,
    required this.onDrag,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  final Widget child;
  final VoidCallback onTap;
  final ValueChanged<int> onDoubleTap;
  final ValueChanged<bool> onZoom;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onDragCancel;

  @override
  State<_VideoStage> createState() => _VideoStageState();
}

class _VideoStageState extends State<_VideoStage> {
  final _t = TransformationController();
  bool _zoomed = false;
  Offset _tapAt = Offset.zero;
  Offset _moved = Offset.zero;
  bool _dragging = false;
  bool _ignore = false;

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _start(ScaleStartDetails d) {
    _moved = Offset.zero;
    _dragging = false;
    _ignore = _zoomed || d.pointerCount > 1;
  }

  void _update(ScaleUpdateDetails d) {
    final zoomed = _t.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed) {
      setState(() => _zoomed = zoomed);
      widget.onZoom(zoomed);
    }
    if (d.pointerCount > 1 || _zoomed) {
      if (_dragging) widget.onDragCancel();
      _dragging = false;
      _ignore = true;
      return;
    }
    if (_ignore) return;
    if (!_dragging) {
      _moved += d.focalPointDelta;
      if (_moved.distance < 12) return;
      if (_moved.dy <= _moved.dx.abs()) {
        _ignore = true;
        return;
      }
      _dragging = true;
      widget.onDrag(_moved.dy);
      return;
    }
    widget.onDrag(d.focalPointDelta.dy);
  }

  void _end(ScaleEndDetails d) {
    if (_dragging) widget.onDragEnd(d.velocity.pixelsPerSecond.dy);
    _dragging = false;
    if (_t.value.getMaxScaleOnAxis() <= 1.01) {
      _t.value = Matrix4.identity();
      if (_zoomed) {
        setState(() => _zoomed = false);
        widget.onZoom(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTapDown: (d) => _tapAt = d.localPosition,
        onDoubleTap: () {
          final x = _tapAt.dx / math.max(1, box.maxWidth);
          widget.onDoubleTap(x < .5 ? -10 : 10);
        },
        child: InteractiveViewer(
          transformationController: _t,
          minScale: 1,
          maxScale: 4,
          panEnabled: _zoomed,
          onInteractionStart: _start,
          onInteractionUpdate: _update,
          onInteractionEnd: _end,
          child: SizedBox(width: box.maxWidth, height: box.maxHeight, child: ColoredBox(color: Colors.transparent, child: widget.child)),
        ),
      ),
    );
  }
}

