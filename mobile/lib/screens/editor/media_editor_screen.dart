import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:trevix_video/trevix_video.dart';
import 'package:video_player/video_player.dart';

import '../../core/appearance.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_picker.dart';
import '../../widgets/gif_picker.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/media_gallery.dart';
import '../../widgets/story_layers.dart' show storyFilterMatrix;
import '../../widgets/twemoji_emoji.dart';
import '../../widgets/emoji_text.dart';

/// Archivo que se va a editar antes de subirlo.
class MediaEditItem {
  const MediaEditItem({required this.path, this.isVideo = false, this.livePath});

  factory MediaEditItem.fromPick(GalleryPick p) => MediaEditItem(path: p.path, isVideo: p.isVideo, livePath: p.livePath);

  final String path;
  final bool isVideo;
  final String? livePath;
}

/// Opciones de envío del chat: comentario y vista temporal.
class ChatMediaOptions {
  ChatMediaOptions({this.viewSeconds = const [0, 3, 5, 10], this.stickers = true, this.caption = '', this.editing = false});
  final List<int> viewSeconds;
  final bool stickers;

  /// Se edita un contenido ya enviado: no admite vista temporal.
  final bool editing;
  String caption;
  int? view;
}

class EditedMedia {
  const EditedMedia({required this.path, this.isVideo = false, this.livePath, this.seconds, this.poster});

  final String path;
  final bool isVideo;
  final String? livePath;
  final double? seconds;
  final String? poster;
}

/// Abre el editor común. Devuelve null si se cancela.
Future<List<EditedMedia>?> editMedia(
  BuildContext context,
  List<MediaEditItem> items, {
  int? maxSeconds,
  bool preserveLive = false,
  bool allowMotion = true,
  bool allowCover = false,
  String? confirmLabel,
  ChatMediaOptions? chat,
  int initialIndex = 0,
}) {
  if (items.isEmpty) return Future.value(const []);
  return Navigator.of(context).push<List<EditedMedia>>(
    CupertinoPageRoute(
      fullscreenDialog: true,
      builder: (_) => MediaEditorScreen(
        items: items,
        maxSeconds: maxSeconds,
        preserveLive: preserveLive,
        allowMotion: allowMotion,
        allowCover: allowCover,
        confirmLabel: confirmLabel,
        chat: chat,
        initialIndex: initialIndex,
      ),
    ),
  );
}

Future<EditedMedia?> editOneMedia(
  BuildContext context,
  MediaEditItem item, {
  int? maxSeconds,
  bool preserveLive = false,
  bool allowMotion = true,
  bool allowCover = false,
}) async {
  final r = await editMedia(context, [item],
      maxSeconds: maxSeconds, preserveLive: preserveLive, allowMotion: allowMotion, allowCover: allowCover);
  return r == null || r.isEmpty ? null : r.first;
}

/// Foto suelta fuera del chat y de los reels: se usa el archivo original, sin el editor de contenido.
Future<String?> editImageBeforeUpload(BuildContext context, String path) async => path;

const mediaEditFilters = <(String?, String)>[
  (null, 'Original'),
  ('vivid', 'Vívido'),
  ('warm', 'Cálido'),
  ('cool', 'Frío'),
  ('mono', 'Blanco y negro'),
  ('vintage', 'Vintage'),
  ('fade', 'Suave'),
  ('dramatic', 'Dramático'),
  ('rose', 'Rosa'),
  ('noir', 'Noir'),
];

List<double> composeColorMatrices(List<double> a, List<double> b) {
  final out = List<double>.filled(20, 0);
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 5; c++) {
      var v = c == 4 ? b[r * 5 + 4] : 0.0;
      for (var k = 0; k < 4; k++) {
        v += b[r * 5 + k] * a[k * 5 + c];
      }
      out[r * 5 + c] = v;
    }
  }
  return out;
}

const _palette = <Color>[
  Colors.white,
  Colors.black,
  Tx.danger,
  Tx.warning,
  Tx.success,
  Tx.cyan,
  Tx.blue,
  Tx.purple500,
  Tx.pink,
];

class _Layer {
  _Layer({required this.kind, required this.text, this.color = Colors.white, this.gif, this.pos = const Offset(.5, .45), this.scale = 1, this.rotation = 0});
  final String kind;
  String text;
  Color color;
  final Gif? gif;
  Offset pos;
  double scale;
  double rotation;

  _Layer copy() => _Layer(kind: kind, text: text, color: color, gif: gif, pos: pos, scale: scale, rotation: rotation);
}

class _Stroke {
  _Stroke(this.color, this.width, [List<Offset>? points]) : points = points ?? [];
  final Color color;
  final double width;
  final List<Offset> points;
  _Stroke copy() => _Stroke(color, width, List.of(points));
}

class _Edit {
  double? aspect;
  bool contain = false;
  int turns = 0;
  double zoom = 1;
  Offset pan = Offset.zero;
  String? filter;
  double brightness = 0;
  double contrast = 0;
  double saturation = 0;
  double start = 0;
  double end = 0;
  double? cover;
  bool muted = false;
  bool live = false;
  bool animate = false;
  List<_Layer> layers = [];
  List<_Stroke> strokes = [];

  _Edit copy() => _Edit()
    ..aspect = aspect
    ..contain = contain
    ..turns = turns
    ..zoom = zoom
    ..pan = pan
    ..filter = filter
    ..brightness = brightness
    ..contrast = contrast
    ..saturation = saturation
    ..start = start
    ..end = end
    ..cover = cover
    ..muted = muted
    ..live = live
    ..animate = animate
    ..layers = [for (final l in layers) l.copy()]
    ..strokes = [for (final s in strokes) s.copy()];

  List<double>? get matrix {
    var m = storyFilterMatrix(filter);
    if (brightness == 0 && contrast == 0 && saturation == 0) return m;
    m ??= const <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
    final b = brightness * 80;
    final c = 1 + contrast * .6;
    final o = 128 * (1 - c);
    final s = 1 + saturation;
    const lr = .2126, lg = .7152, lb = .0722;
    m = composeColorMatrices(m, [1, 0, 0, 0, b, 0, 1, 0, 0, b, 0, 0, 1, 0, b, 0, 0, 0, 1, 0]);
    m = composeColorMatrices(m, [c, 0, 0, 0, o, 0, c, 0, 0, o, 0, 0, c, 0, o, 0, 0, 0, 1, 0]);
    m = composeColorMatrices(m, [
      lr * (1 - s) + s, lg * (1 - s), lb * (1 - s), 0, 0,
      lr * (1 - s), lg * (1 - s) + s, lb * (1 - s), 0, 0,
      lr * (1 - s), lg * (1 - s) + s, lb * (1 - s), 0, 0,
      0, 0, 0, 1, 0,
    ]);
    return m;
  }
}

class _Entry {
  _Entry(this.item, this.edit) : initial = edit.copy();
  final MediaEditItem item;
  _Edit edit;
  final _Edit initial;
  final List<_Edit> undo = [];
  Size? size;
  double duration = 0;
  String? thumb;
  List<String> frames = [];
  bool failed = false;
}

class MediaEditorScreen extends StatefulWidget {
  const MediaEditorScreen({
    super.key,
    required this.items,
    this.maxSeconds,
    this.preserveLive = false,
    this.allowMotion = true,
    this.allowCover = false,
    this.confirmLabel,
    this.chat,
    this.initialIndex = 0,
  });

  final List<MediaEditItem> items;
  final int? maxSeconds;
  /// Las historias suben la foto y su clip por separado.
  final bool preserveLive;
  final bool allowMotion;
  final bool allowCover;
  final String? confirmLabel;
  final ChatMediaOptions? chat;
  final int initialIndex;

  @override
  State<MediaEditorScreen> createState() => _MediaEditorScreenState();
}

class _MediaEditorScreenState extends State<MediaEditorScreen> with SingleTickerProviderStateMixin {
  late final List<_Entry> _entries;
  int _index = 0;
  late final _caption = EmojiEditingController(text: widget.chat?.caption ?? '');
  final _boundary = GlobalKey();
  final _toolScroll = ScrollController();
  VideoPlayerController? _video;
  int _loadToken = 0;
  String _panel = '';
  bool _busy = false;
  bool _hideBase = false;
  bool _captureStill = false;
  bool _cancelled = false;
  double? _progress;
  Color _color = Colors.white;
  double _baseScale = 1;
  double _baseRotation = 0;
  double _baseZoom = 1;
  Size _canvasSize = const Size(360, 450);
  late final AnimationController _motion = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  _Entry get _entry => _entries[_index];
  _Edit get _e => _entry.edit;

  @override
  void initState() {
    super.initState();
    _entries = [
      for (final item in widget.items)
        _Entry(item, _Edit()..live = item.livePath != null && widget.allowMotion),
    ];
    _motion.addListener(() {
      if (mounted && _e.animate) setState(() {});
    });
    _init();
  }

  Future<void> _init() async {
    for (final en in _entries) {
      try {
        if (en.item.isVideo) {
          final c = VideoPlayerController.file(File(en.item.path));
          try {
            await c.initialize();
            en.size = c.value.size;
            en.duration = c.value.duration.inMilliseconds / 1000;
          } finally {
            await c.dispose();
          }
        } else {
          final buffer = await ui.ImmutableBuffer.fromFilePath(en.item.path);
          final descriptor = await ui.ImageDescriptor.encoded(buffer);
          en.size = Size(descriptor.width.toDouble(), descriptor.height.toDouble());
          descriptor.dispose();
          buffer.dispose();
          if (en.item.livePath != null) {
            final c = VideoPlayerController.file(File(en.item.livePath!));
            try {
              await c.initialize();
              en.duration = c.value.duration.inMilliseconds / 1000;
            } catch (_) {
              en.edit.live = false;
            } finally {
              await c.dispose();
            }
          }
        }
        if (en.size == null || en.size!.isEmpty) en.failed = true;
      } catch (_) {
        en.failed = true;
      }
      en.edit.end = _limitEnd(en);
      en.initial.end = en.edit.end;
      en.initial.live = en.edit.live;
      if (!mounted) return;
    }
    if (mounted) setState(() => _initialized = true);
    await _activate(widget.initialIndex.clamp(0, _entries.length - 1));
    unawaited(_loadThumbs());
  }

  double _limitEnd(_Entry en) {
    final max = widget.maxSeconds;
    if (max != null && max > 0 && en.duration > max) return max.toDouble();
    return en.duration;
  }

  Future<String?> _frame(String path, double seconds, int side) async {
    try {
      final dir = await getTemporaryDirectory();
      final dest = '${dir.path}/edit_frame_${DateTime.now().microsecondsSinceEpoch}_${math.Random().nextInt(9999)}.jpg';
      final ok = await FcNativeVideoThumbnail().saveThumbnailToFile(
        srcFile: path,
        destFile: dest,
        width: side,
        height: side,
        quality: 80,
        at: FcVideoThumbnailTime((seconds * 1000).round(), FcVideoThumbnailTimeUnit.milliseconds),
      );
      return ok && await File(dest).exists() ? dest : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadThumbs() async {
    for (final en in _entries) {
      if (!mounted) return;
      if (!en.item.isVideo) {
        en.thumb = en.item.path;
      } else {
        en.thumb = await _frame(en.item.path, 0, 240);
      }
      if (mounted) setState(() {});
    }
    for (final en in _entries) {
      if (!en.item.isVideo && en.item.livePath == null) continue;
      final path = en.item.isVideo ? en.item.path : en.item.livePath!;
      if (en.duration <= 0) continue;
      for (var i = 0; i < 6; i++) {
        if (!mounted) return;
        final f = await _frame(path, en.duration * (i + .5) / 6, 160);
        if (f != null) en.frames.add(f);
      }
      if (mounted) setState(() {});
    }
  }

  String? _videoSource(_Entry en) {
    if (en.item.isVideo) return en.item.path;
    if (en.edit.live) return en.item.livePath;
    return null;
  }

  Future<void> _activate(int i) async {
    final token = ++_loadToken;
    final old = _video;
    setState(() {
      _index = i;
      _video = null;
    });
    old?.removeListener(_onVideo);
    await old?.dispose();
    if (!mounted || token != _loadToken) return;
    final source = _videoSource(_entries[i]);
    if (source == null) {
      _syncMotion();
      return;
    }
    final c = VideoPlayerController.file(File(source));
    try {
      await c.initialize();
      if (!mounted || token != _loadToken) {
        await c.dispose();
        return;
      }
      await c.setVolume(_entries[i].item.isVideo && !_entries[i].edit.muted ? 1 : 0);
      await c.seekTo(Duration(milliseconds: (_entries[i].edit.start * 1000).round()));
      c.addListener(_onVideo);
      setState(() => _video = c);
      await c.play();
    } catch (_) {
      await c.dispose();
      if (mounted && token == _loadToken) {
        setState(() {
          if (_entries[i].item.isVideo) {
            _entries[i].failed = true;
          } else {
            _entries[i].edit.live = false;
          }
        });
      }
    }
    _syncMotion();
  }

  bool _looping = false;
  void _onVideo() {
    final c = _video;
    if (c == null || !c.value.isInitialized || _looping) return;
    final pos = c.value.position.inMilliseconds / 1000;
    if (pos >= _e.end - .03 || (c.value.isCompleted)) {
      _looping = true;
      c.seekTo(Duration(milliseconds: (_e.start * 1000).round())).then((_) {
        _looping = false;
        if (mounted && identical(_video, c) && !_busy) c.play();
      });
    }
  }

  void _syncMotion() {
    if (!mounted) return;
    if (_e.animate && !Appearance.motionReduced(context)) {
      if (!_motion.isAnimating) _motion.repeat(reverse: true);
    } else {
      _motion.stop();
    }
  }

  @override
  void dispose() {
    _loadToken++;
    _video?.removeListener(_onVideo);
    _video?.dispose();
    _motion.dispose();
    _caption.dispose();
    _toolScroll.dispose();
    super.dispose();
  }

  void _remember() {
    final h = _entry.undo;
    h.add(_e.copy());
    if (h.length > 40) h.removeAt(0);
  }

  void _change(VoidCallback fn) {
    setState(() {
      _remember();
      fn();
    });
    _syncMotion();
  }

  void _restore(_Edit next) {
    final wasLive = _e.live;
    setState(() => _entry.edit = next);
    _video?.setVolume(_entry.item.isVideo && !next.muted ? 1 : 0);
    if (wasLive != next.live) _activate(_index);
    _syncMotion();
  }

  void _undo() {
    if (_entry.undo.isEmpty) return;
    _restore(_entry.undo.removeLast());
  }

  void _reset() {
    _remember();
    _restore(_entry.initial.copy());
    setState(() => _panel = '');
  }

  bool _isMotion(_Entry en) => en.item.isVideo || en.edit.live;

  double _aspectOf(_Entry en) {
    final e = en.edit;
    if (e.aspect != null) return e.aspect!;
    final s = en.size ?? const Size(1, 1);
    final a = s.width / s.height;
    return e.turns.isOdd ? 1 / a : a;
  }

  bool _trimmed(_Entry en) =>
      _isMotion(en) && (en.edit.start > .05 || en.edit.end < en.duration - .05);

  bool _visualChanged(_Entry en) {
    final e = en.edit;
    return e.aspect != null ||
        e.turns != 0 ||
        e.zoom != 1 ||
        e.pan != Offset.zero ||
        e.matrix != null ||
        e.layers.isNotEmpty ||
        e.strokes.isNotEmpty;
  }

  bool _changed(_Entry en) =>
      _visualChanged(en) || _trimmed(en) || en.edit.muted || en.edit.animate || en.edit.live != en.initial.live;

  // ---- Capas ----

  Future<void> _text([_Layer? layer]) async {
    final controller = TextEditingController(text: layer?.text ?? '');
    var color = layer?.color ?? _color;
    final result = await showDialog<(String, Color)>(
      context: context,
      builder: (ctx) => _DisposeWithDialog(
        controller: controller,
        child: TxDark.scope(
        ctx,
        StatefulBuilder(
          builder: (ctx, set) => _dialog(
            ctx,
            title: tr('Texto'),
            onDone: () => Navigator.pop(ctx, (controller.text.trim(), color)),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 200,
                maxLines: 3,
                minLines: 1,
                cursorColor: color.computeLuminance() < .2 ? Colors.black : Colors.white,
                style: TxDark.body(18, weight: FontWeight.w600, color: color),
                decoration: _dialogField(tr('Escribe algo…'), light: color.computeLuminance() < .2),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in _palette)
                  GestureDetector(
                    onTap: () => set(() => color = c),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: color == c ? 3 : 1),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
        ),
      )),
    );
    if (result == null || !mounted) return;
    _change(() {
      if (layer != null) {
        if (result.$1.isEmpty) {
          _e.layers.remove(layer);
        } else {
          layer
            ..text = result.$1
            ..color = result.$2;
        }
      } else if (result.$1.isNotEmpty) {
        _e.layers.add(_Layer(kind: 'text', text: result.$1, color: result.$2));
      }
    });
  }

  Future<void> _emoji() async {
    final emoji = await pickEmoji(context, dark: true);
    if (emoji != null && mounted) _change(() => _e.layers.add(_Layer(kind: 'emoji', text: emoji)));
  }

  Future<void> _sticker() async {
    final gif = await pickGif(context, kind: 'sticker');
    if (gif != null && mounted) _change(() => _e.layers.add(_Layer(kind: 'sticker', text: '', gif: gif)));
  }

  // ---- Exportar ----

  Future<String> _capture({required bool overlay, int maxSide = 2048}) async {
    final still = !overlay && !_entry.item.isVideo && _entry.edit.live;
    if (overlay || still) {
      setState(() {
        _hideBase = overlay;
        _captureStill = still;
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    try {
      final boundary = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final natural = _entry.size ?? _canvasSize;
      final longNatural = math.max(natural.width, natural.height);
      final target = math.min(maxSide.toDouble(), math.max(720.0, longNatural));
      final ratio = target / math.max(boundary.size.width, boundary.size.height);
      final image = await boundary.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw Exception('png');
      var bytes = data.buffer.asUint8List();
      // Las fotos muy detalladas pueden superar el límite de 8 MB en PNG.
      var current = ratio;
      while (!overlay && bytes.length > 8 * 1024 * 1024 && current > .2) {
        current *= .75;
        final smaller = await boundary.toImage(pixelRatio: current);
        final encoded = await smaller.toByteData(format: ui.ImageByteFormat.png);
        smaller.dispose();
        if (encoded == null) break;
        bytes = encoded.buffer.asUint8List();
      }
      return await _saveBytes(bytes);
    } finally {
      if ((overlay || still) && mounted) {
        setState(() {
          _hideBase = false;
          _captureStill = false;
        });
        await WidgetsBinding.instance.endOfFrame;
      }
    }
  }

  Future<String> _saveBytes(Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/trevix_edit_${DateTime.now().microsecondsSinceEpoch}.png');
    await out.writeAsBytes(bytes, flush: true);
    return out.path;
  }

  Future<String> _outPath(String prefix) async {
    final dir = await getTemporaryDirectory();
    return '${dir.path}/${prefix}_${DateTime.now().microsecondsSinceEpoch}.mp4';
  }

  Future<String> _render(VideoRenderJob job, int index, int total) async {
    final timer = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      try {
        final p = await TrevixVideo.progress();
        if (p != null && mounted) setState(() => _progress = (index + p) / total);
      } catch (_) {}
    });
    try {
      return await TrevixVideo.render(job);
    } finally {
      timer.cancel();
    }
  }

  bool _initialized = false;

  Future<void> _finish({bool original = false}) async {
    if (_busy || !_initialized) return;
    if (_entries.any((e) => e.failed)) {
      if (original) {
        // Si el editor no puede leer un archivo, permite continuar con los originales.
        Navigator.of(context).pop([
          for (final en in _entries)
            EditedMedia(
              path: en.item.path,
              isVideo: en.item.isVideo,
              livePath: widget.preserveLive ? en.item.livePath : null,
            ),
        ]);
        return;
      }
      toast(context, tr('No se pudo abrir uno de los archivos.'), error: true);
      return;
    }
    if (original) {
      final tooLong = _entries.any((en) =>
          en.item.isVideo && widget.maxSeconds != null && en.duration > widget.maxSeconds! + .5);
      if (tooLong) {
        toast(context, tr('El video es demasiado largo. Recórtalo antes de continuar.'), error: true);
        return;
      }
    }
    setState(() {
      _busy = true;
      _cancelled = false;
      _progress = 0;
      _panel = '';
    });
    await _video?.pause();
    final startIndex = _index;
    final results = <EditedMedia>[];
    try {
      for (var i = 0; i < _entries.length; i++) {
        if (_cancelled) throw Exception('cancel');
        if (_index != i) await _activate(i);
        await _video?.pause();
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        results.add(await _export(i, original: original));
      }
      if (!mounted) return;
      final chat = widget.chat;
      if (chat != null) chat.caption = chat.view == null ? _caption.text.trim() : '';
      Navigator.of(context).pop(results);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _hideBase = false;
        _progress = null;
      });
      if (!_cancelled) toast(context, tr('No se pudo preparar el contenido editado. Inténtalo de nuevo.'), error: true);
      if (_index != startIndex) await _activate(startIndex);
      await _video?.play();
    }
  }

  Future<EditedMedia> _export(int i, {required bool original}) async {
    final en = _entries[i];
    final item = en.item;
    final saved = en.edit;
    if (original) {
      setState(() {
        en.edit = en.initial.copy();
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    try {
      final e = en.edit;
      final aspect = _aspectOf(en);
      final hasLayers = e.layers.isNotEmpty || e.strokes.isNotEmpty;
      final total = _entries.length;

      if (!item.isVideo && !e.live) {
        final still = _visualChanged(en) ? await _capture(overlay: false) : item.path;
        if (!e.animate) return EditedMedia(path: still);
        final black = await _black();
        const ms = 3000;
        final out = await _outPath('trevix_anim');
        await _render(
          VideoRenderJob(
            input: black,
            output: out,
            imageMs: ms,
            aspect: aspect,
            keepAudio: false,
            overlays: [
              VideoOverlay(still, const [
                OverlayKey(0, x: .5, y: .5, width: 1),
                OverlayKey(ms ~/ 2, x: .5, y: .5, width: 1.12),
                OverlayKey(ms, x: .5, y: .5, width: 1),
              ]),
            ],
          ),
          i,
          total,
        );
        return EditedMedia(path: out, isVideo: true, seconds: ms / 1000, poster: still);
      }

      final source = item.isVideo ? item.path : item.livePath!;
      final keepLive = !item.isVideo && widget.preserveLive;
      final needsRender = _visualChanged(en) || _trimmed(en) || e.muted;
      var output = source;
      if (needsRender) {
        final overlay = hasLayers ? await _capture(overlay: true, maxSide: 1080) : null;
        final out = await _outPath('trevix_video');
        output = await _render(
          VideoRenderJob(
            input: source,
            output: out,
            startMs: (e.start * 1000).round(),
            endMs: _trimmed(en) ? (e.end * 1000).round() : null,
            aspect: e.aspect,
            contain: e.contain,
            colorMatrix: e.matrix,
            keepAudio: item.isVideo && !e.muted,
            overlays: [
              if (overlay != null) VideoOverlay(overlay, const [OverlayKey(0, x: .5, y: .5, width: 1)]),
            ],
          ),
          i,
          total,
        );
      }
      final seconds = math.max(.1, e.end - e.start);
      if (keepLive) {
        final still = _visualChanged(en) ? await _capture(overlay: false) : item.path;
        return EditedMedia(path: still, livePath: output, seconds: seconds);
      }
      String? poster;
      if (item.isVideo) {
        if (e.cover != null || needsRender) {
          final at = ((e.cover ?? e.start) - e.start).clamp(0.0, math.max(0.0, seconds - .05)).toDouble();
          poster = await _frame(output, at, 1080);
        }
      } else {
        poster = _visualChanged(en) ? await _capture(overlay: false) : item.path;
      }
      return EditedMedia(path: output, isVideo: true, seconds: seconds, poster: poster);
    } finally {
      if (original && mounted) setState(() => en.edit = saved);
    }
  }

  Future<String> _black() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final aspect = _aspectOf(_entry);
    final w = aspect >= 1 ? 1080 : (1080 * aspect).round();
    final h = aspect >= 1 ? (1080 / aspect).round() : 1080;
    canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = Colors.black);
    final image = await recorder.endRecording().toImage(w, h);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return _saveBytes(data!.buffer.asUint8List());
  }

  void _cancelExport() {
    _cancelled = true;
    TrevixVideo.cancel().ignore();
  }

  // ---- Interfaz ----

  Widget _surface({required Widget child, EdgeInsets padding = EdgeInsets.zero, double radius = 20, Color? fill, bool frosted = false}) {
    if (Appearance.instance.liquidGlass) {
      return LiquidGlassPane(
        borderRadius: BorderRadius.circular(radius),
        padding: padding,
        sigma: 8,
        frosted: frosted,
        dark: true,
        fill: fill ?? Tx.alpha(TxDark.surface1, .62),
        child: child,
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(color: TxDark.surface2, borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
  }

  Widget _icon(IconData icon, String label, VoidCallback? onTap) => Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, color: onTap == null ? Colors.white.withAlpha(125) : Colors.white, size: 20),
          ),
        ),
      );

  Duration get _motionTime => Appearance.motionReduced(context) ? Duration.zero : const Duration(milliseconds: 220);

  Widget _round(IconData icon, {bool active = false, double size = 44, String? badge}) => AnimatedContainer(
        duration: _motionTime,
        curve: Curves.easeOutCubic,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: active ? Tx.brand : null,
          color: active ? null : (Appearance.instance.liquidGlass ? Colors.white.withAlpha(24) : Colors.white.withAlpha(28)),
          border: active ? null : Border.all(color: Colors.white.withAlpha(Appearance.instance.liquidGlass ? 60 : 24)),
        ),
        child: badge != null
            ? Text(badge, style: TxDark.body(12.5, weight: FontWeight.w700, color: Colors.white))
            : Icon(icon, size: size * .45, color: Colors.white),
      );

  Widget _base(Size size) {
    final en = _entry;
    final e = en.edit;
    Widget media;
    final c = _video;
    if (_isMotion(en) && c != null && c.value.isInitialized && !_captureStill) {
      media = FittedBox(
        fit: e.contain ? BoxFit.contain : BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
      );
    } else if (en.item.isVideo) {
      media = en.thumb == null
          ? const ColoredBox(color: Colors.black)
          : Image.file(File(en.thumb!), fit: e.contain ? BoxFit.contain : BoxFit.cover);
    } else {
      media = Image.file(
        File(en.item.path),
        fit: e.contain ? BoxFit.contain : BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 2048,
      );
    }
    if (e.turns != 0 && !_isMotion(en)) {
      // Gira la imagen conservando el encuadre.
      media = LayoutBuilder(builder: (context, box) {
        final odd = e.turns.isOdd;
        return OverflowBox(
          minWidth: 0,
          minHeight: 0,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: RotatedBox(
            quarterTurns: e.turns,
            child: SizedBox(
              width: odd ? box.maxHeight : box.maxWidth,
              height: odd ? box.maxWidth : box.maxHeight,
              child: Image.file(
                File(en.item.path),
                fit: e.contain ? BoxFit.contain : BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: 2048,
              ),
            ),
          ),
        );
      });
    }
    var zoom = e.zoom;
    if (e.animate && !_hideBase) {
      zoom *= 1 + .12 * Curves.easeInOut.transform(_motion.value);
    }
    if (zoom != 1 || e.pan != Offset.zero) {
      media = Transform.translate(
        offset: Offset(e.pan.dx * size.width, e.pan.dy * size.height),
        child: Transform.scale(scale: zoom, child: media),
      );
    }
    final m = e.matrix;
    if (m != null) media = ColorFiltered(colorFilter: ColorFilter.matrix(m), child: media);
    return ColoredBox(color: Colors.black, child: SizedBox.expand(child: media));
  }

  Widget _layerContent(_Layer l) {
    switch (l.kind) {
      case 'emoji':
        return TwemojiEmoji(l.text, size: 58);
      case 'sticker':
        final g = l.gif!;
        return SizedBox(
          width: 130,
          height: 130 / g.aspect,
          child: Image.network(g.url, fit: BoxFit.contain, gaplessPlayback: true,
              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        );
      default:
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: TxEmojiText(
            l.text,
            textAlign: TextAlign.center,
            style: TxDark.display(28, color: l.color).copyWith(
              shadows: const [Shadow(blurRadius: 6, color: Colors.black45)],
            ),
          ),
        );
    }
  }

  Widget _canvas(Size size) {
    _canvasSize = size;
    final e = _e;
    final drawing = _panel == 'draw';
    final cropping = _panel == 'crop' && !_isMotion(_entry);
    return RepaintBoundary(
      key: _boundary,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: ClipRect(
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            if (!_hideBase)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () {
                    final c = _video;
                    if (c == null) return;
                    setState(() {
                      c.value.isPlaying ? c.pause() : c.play();
                    });
                  },
                  onScaleStart: cropping
                      ? (_) {
                          _remember();
                          _baseZoom = e.zoom;
                        }
                      : null,
                  onScaleUpdate: cropping
                      ? (d) => setState(() {
                            e.zoom = (_baseZoom * d.scale).clamp(1.0, 4.0);
                            final limit = (e.zoom - 1) / 2 + .25;
                            e.pan = Offset(
                              (e.pan.dx + d.focalPointDelta.dx / size.width).clamp(-limit, limit),
                              (e.pan.dy + d.focalPointDelta.dy / size.height).clamp(-limit, limit),
                            );
                          })
                      : null,
                  child: _base(size),
                ),
              ),
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _DrawPainter(e.strokes)))),
            for (final l in e.layers)
              Positioned(
                left: l.pos.dx * size.width,
                top: l.pos.dy * size.height,
                child: FractionalTranslation(
                  translation: const Offset(-.5, -.5),
                  child: IgnorePointer(
                    ignoring: drawing || _busy,
                    child: GestureDetector(
                      onTap: l.kind == 'text' ? () => _text(l) : null,
                      onLongPress: () => _change(() => e.layers.remove(l)),
                      onScaleStart: (_) {
                        _remember();
                        _baseScale = l.scale;
                        _baseRotation = l.rotation;
                      },
                      onScaleUpdate: (d) => setState(() {
                        l.pos = Offset(
                          (l.pos.dx + d.focalPointDelta.dx / size.width).clamp(0.0, 1.0),
                          (l.pos.dy + d.focalPointDelta.dy / size.height).clamp(0.0, 1.0),
                        );
                        l.scale = (_baseScale * d.scale).clamp(.3, 5.0);
                        l.rotation = _baseRotation + d.rotation;
                      }),
                      child: Transform.rotate(
                        angle: l.rotation,
                        child: Transform.scale(scale: l.scale, child: _layerContent(l)),
                      ),
                    ),
                  ),
                ),
              ),
            if (drawing)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (d) => setState(() {
                    _remember();
                    e.strokes.add(_Stroke(_color, .012)..points.add(Offset(d.localPosition.dx / size.width, d.localPosition.dy / size.height)));
                  }),
                  onPanUpdate: (d) {
                    if (e.strokes.isEmpty) return;
                    setState(() => e.strokes.last.points.add(Offset(d.localPosition.dx / size.width, d.localPosition.dy / size.height)));
                  },
                ),
              ),
          ]),
        ),
      ),
    );
  }


  Widget _chip(String label, bool selected, VoidCallback onTap, {IconData? icon}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: _busy ? null : onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(
              gradient: selected ? Tx.brand : null,
              color: selected ? null : Colors.white.withAlpha(30),
              border: Border.all(color: selected ? Colors.transparent : Colors.white.withAlpha(36)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 16, color: Colors.white), const SizedBox(width: 5)],
              Text(label, style: TxDark.body(13, weight: FontWeight.w600, color: Colors.white)),
            ]),
          ),
        ),
      );

  Widget _row(List<Widget> children) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(children: children),
      );

  String _time(double s) {
    final v = s < 0 ? 0.0 : s;
    final m = v ~/ 60;
    final sec = v - m * 60;
    return '$m:${sec.toStringAsFixed(1).padLeft(4, '0')}';
  }

  Widget _timeline() {
    final en = _entry;
    if (en.frames.isEmpty) {
      return Container(height: 44, decoration: BoxDecoration(color: TxDark.surface3, borderRadius: BorderRadius.circular(10)));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 44,
        child: Row(children: [
          for (final f in en.frames) Expanded(child: Image.file(File(f), fit: BoxFit.cover, height: 44, gaplessPlayback: true)),
        ]),
      ),
    );
  }

  Widget _slider(String label, double value, ValueChanged<double> onChanged) => Row(children: [
        SizedBox(width: 92, child: Text(label, style: TxDark.body(13, color: TxDark.muted))),
        Expanded(
          child: Slider(
            value: value,
            min: -1,
            max: 1,
            activeColor: Tx.purple500,
            inactiveColor: Colors.white24,
            onChangeStart: (_) => _remember(),
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        ),
      ]);

  Widget _panelView() {
    final e = _e;
    final en = _entry;
    switch (_panel) {
      case 'crop':
        const ratios = <(String, double?)>[('Original', null), ('1:1', 1), ('4:5', .8), ('9:16', 9 / 16), ('16:9', 16 / 9), ('3:4', .75)];
        return Column(mainAxisSize: MainAxisSize.min, children: [
          _row([
            for (final r in ratios)
              _chip(r.$2 == null ? tr('Original') : r.$1, e.aspect == r.$2, () => _change(() {
                    e.aspect = r.$2;
                    e.pan = Offset.zero;
                    e.zoom = 1;
                  })),
          ]),
          const SizedBox(height: 8),
          _row([
            if (!_isMotion(en))
              _chip(tr('Girar'), e.turns != 0, () => _change(() {
                    e.turns = (e.turns + 1) % 4;
                    e.pan = Offset.zero;
                  }), icon: CupertinoIcons.rotate_right),
            if (e.aspect != null) ...[
              _chip(tr('Llenar'), !e.contain, () => _change(() => e.contain = false)),
              _chip(tr('Ajustar'), e.contain, () => _change(() => e.contain = true)),
            ],
            if (!_isMotion(en))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Text(tr('Mueve o pellizca la foto para encuadrarla'), style: TxDark.body(12, color: TxDark.muted)),
              ),
          ]),
        ]);
      case 'filters':
        final preview = en.item.isVideo ? en.thumb : en.item.path;
        return _row([
          for (final f in mediaEditFilters)
            GestureDetector(
              onTap: () => _change(() => e.filter = f.$1),
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: e.filter == f.$1 ? Tx.purple500 : Colors.transparent, width: 2),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: preview == null
                          ? const ColoredBox(color: TxDark.surface3)
                          : ColorFiltered(
                              colorFilter: ColorFilter.matrix(storyFilterMatrix(f.$1) ??
                                  const <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0]),
                              child: Image.file(File(preview), fit: BoxFit.cover, cacheWidth: 160),
                            ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(tr(f.$2), style: TxDark.body(11.5, color: e.filter == f.$1 ? Colors.white : TxDark.muted)),
                ]),
              ),
            ),
        ]);
      case 'adjust':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _slider(tr('Brillo'), e.brightness, (v) => e.brightness = v),
            _slider(tr('Contraste'), e.contrast, (v) => e.contrast = v),
            _slider(tr('Saturación'), e.saturation, (v) => e.saturation = v),
          ]),
        );
      case 'draw':
        return _row([
          for (final c in _palette)
            GestureDetector(
              onTap: () => setState(() => _color = c),
              child: Container(
                width: 30,
                height: 30,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: _color == c ? 3 : 1),
                ),
              ),
            ),
        ]);
      case 'trim':
        if (en.duration <= 0) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Text('${_time(e.start)} – ${_time(e.end)}', style: TxDark.body(13, weight: FontWeight.w600)),
              const Spacer(),
              Text(_time(e.end - e.start), style: TxDark.body(13, color: TxDark.muted)),
              if (en.item.isVideo) ...[
                const SizedBox(width: 12),
                _chip(e.muted ? tr('Sin sonido') : tr('Con sonido'), e.muted, () {
                  _change(() => e.muted = !e.muted);
                  _video?.setVolume(_e.muted ? 0 : 1);
                }, icon: e.muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_2_fill),
              ],
            ]),
            const SizedBox(height: 8),
            Stack(alignment: Alignment.center, children: [
              _timeline(),
              Positioned.fill(
                child: LayoutBuilder(builder: (context, box) {
                  final left = box.maxWidth * (e.start / en.duration);
                  final right = box.maxWidth * (1 - e.end / en.duration);
                  return Stack(children: [
                    Positioned(left: 0, top: 0, bottom: 0, width: left, child: const ColoredBox(color: Colors.black54)),
                    Positioned(right: 0, top: 0, bottom: 0, width: right, child: const ColoredBox(color: Colors.black54)),
                  ]);
                }),
              ),
            ]),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: Tx.purple500,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 9),
              ),
              child: RangeSlider(
                values: RangeValues(e.start.clamp(0, en.duration), e.end.clamp(0, en.duration)),
                min: 0,
                max: en.duration,
                onChangeStart: (_) => _remember(),
                onChanged: (v) {
                  var a = v.start;
                  var b = v.end;
                  final minSpan = math.min(.3, en.duration);
                  final max = widget.maxSeconds?.toDouble();
                  if (b - a < minSpan) return;
                  if (max != null && b - a > max) {
                    if ((a - e.start).abs() > (b - e.end).abs()) {
                      b = a + max;
                    } else {
                      a = b - max;
                    }
                  }
                  setState(() {
                    e.start = a;
                    e.end = b;
                    if (e.cover != null) e.cover = e.cover!.clamp(a, b).toDouble();
                  });
                },
                onChangeEnd: (_) async {
                  await _video?.seekTo(Duration(milliseconds: (_e.start * 1000).round()));
                  await _video?.play();
                },
              ),
            ),
          ]),
        );
      case 'cover':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _timeline(),
            Slider(
              value: (e.cover ?? e.start).clamp(e.start, e.end).toDouble(),
              min: e.start,
              max: e.end > e.start ? e.end : e.start + .01,
              activeColor: Tx.purple500,
              onChangeStart: (_) => _remember(),
              onChanged: (v) {
                setState(() => e.cover = v);
                _video?.pause();
                _video?.seekTo(Duration(milliseconds: (v * 1000).round()));
              },
            ),
            Text(tr('Elige el fotograma que se verá como portada'), style: TxDark.body(12, color: TxDark.muted)),
          ]),
        );
      case 'motion':
        return Column(mainAxisSize: MainAxisSize.min, children: [
          _row([
            if (en.item.livePath != null && widget.allowMotion) ...[
              _chip(tr('Foto en movimiento'), e.live, () {
                if (e.live) return;
                _change(() {
                  e.live = true;
                  e.animate = false;
                  e.turns = 0;
                  e.zoom = 1;
                  e.pan = Offset.zero;
                });
                _activate(_index);
              }, icon: CupertinoIcons.circle_grid_hex_fill),
              _chip(tr('Foto fija'), !e.live, () {
                _change(() {
                  e.live = false;
                  e.animate = false;
                });
                _activate(_index);
              }, icon: CupertinoIcons.photo),
            ] else
              _chip(tr('Foto fija'), true, () => _change(() => e.animate = false), icon: CupertinoIcons.photo),
          ]),
        ]);
      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> _editCaption() async {
    final chat = widget.chat;
    if (chat == null || chat.view != null) return;
    final ctrl = EmojiEditingController(text: _caption.text);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => _DisposeWithDialog(
        controller: ctrl,
        child: TxDark.scope(
        ctx,
        _dialog(
          ctx,
          title: tr('Comentario'),
          onDone: () => Navigator.pop(ctx, ctrl.text),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: 500,
            minLines: 1,
            maxLines: 4,
            cursorColor: Colors.white,
            style: TxDark.body(15, color: Colors.white),
            decoration: _dialogField(tr('Añade un comentario…')),
          ),
        ),
      )),
    );
    if (next != null && mounted) setState(() => _caption.text = next);
  }

  /// Campo oscuro del editor; con texto negro se aclara el fondo para que se lea.
  InputDecoration _dialogField(String hint, {bool light = false}) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.white.withAlpha(50)));
    return fieldDecoration(hint).copyWith(
      filled: true,
      fillColor: light ? const Color(0xFFF4F4F5) : TxDark.surface4,
      hintStyle: TxDark.body(15, color: light ? const Color(0xFF52525B) : const Color(0xFFB4B4BC)),
      counterStyle: TxDark.body(11, color: const Color(0xFFB4B4BC)),
      border: border,
      enabledBorder: border,
    );
  }

  Widget _dialog(BuildContext ctx, {required String title, required Widget content, required VoidCallback onDone}) => Dialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: _surface(
          radius: Tx.radiusXl,
          fill: Tx.alpha(TxDark.surface2, .78),
          frosted: true,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: TxDark.display(19, color: Colors.white)),
              const SizedBox(height: 14),
              content,
              const SizedBox(height: 12),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('Cancelar'), style: TxDark.body(15, weight: FontWeight.w600, color: Colors.white)),
                ),
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(40 / 2.6)),
                  child: TextButton(
                    onPressed: onDone,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40 / 2.6)),
                    ),
                    child: Text(tr('Listo'), style: TxDark.body(15, weight: FontWeight.w700, color: Colors.white)),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      );

  String _viewLabel(int? o) => o == null ? tr('Normal') : (o == 0 ? tr('1 vez') : '$o s');

  Future<void> _chooseView() async {
    final chat = widget.chat;
    if (chat == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SheetFrame(
        dark: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Vista temporal'), textAlign: TextAlign.center, style: TxDark.display(17, color: Colors.white)),
          const SizedBox(height: 12),
          for (final o in <int?>[null, ...chat.viewSeconds])
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                setState(() => chat.view = o);
                Navigator.pop(ctx);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
                child: Row(children: [
                  Icon(o == null ? CupertinoIcons.chat_bubble : (o == 0 ? CupertinoIcons.eye : CupertinoIcons.timer), size: 21, color: Colors.white),
                  const SizedBox(width: 14),
                  Expanded(child: Text(_viewLabel(o), style: TxDark.body(16, weight: FontWeight.w500, color: Colors.white))),
                  if (chat.view == o) Icon(CupertinoIcons.checkmark_alt, size: 20, color: Tx.purple500),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  void _menu() {
    actionSheet(context, [
      SheetAction(tr('Usar original'), CupertinoIcons.photo, () => _finish(original: true)),
    ], dark: true);
  }

  Widget _sendRow() {
    final chat = widget.chat;
    final ready = _initialized && _entry.size != null;
    final label = widget.confirmLabel ?? tr('Listo');
    if (chat == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        child: GradientButton(label: label, height: 46, onPressed: ready ? () => _finish() : null),
      );
    }
    final caption = _caption.text.trim();
    final view = chat.view;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            onTap: _busy || view != null ? null : _editCaption,
            child: _surface(
              radius: 23,
              child: Container(
                height: 46,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TxEmojiText(
                  view != null
                      ? (view == 0 ? tr('Se podrá ver una sola vez.') : tr('Se podrá ver una vez durante {n} segundos.', {'n': view}))
                      : (caption.isEmpty ? tr('Añade un comentario…') : caption),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TxDark.body(14, color: caption.isEmpty || view != null ? const Color(0xFFC8C8D0) : Colors.white),
                ),
              ),
            ),
          ),
        ),
        if (chat.viewSeconds.isNotEmpty && !chat.editing) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: tr('Vista temporal'),
            child: GestureDetector(
              onTap: _busy ? null : _chooseView,
              child: _round(
                CupertinoIcons.timer,
                size: 46,
                active: view != null,
                badge: view == null ? null : (view == 0 ? '1' : '${view}s'),
              ),
            ),
          ),
        ],
        const SizedBox(width: 8),
        Tooltip(
          message: label,
          child: GestureDetector(
            onTap: ready ? () => _finish() : null,
            child: AnimatedOpacity(
              duration: _motionTime,
              opacity: ready ? 1 : .45,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: Tx.brand,
                  boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .38), blurRadius: 18, offset: const Offset(0, 6))],
                ),
                child: Icon(chat.editing ? CupertinoIcons.check_mark : CupertinoIcons.paperplane_fill, color: Colors.white, size: 20),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  List<(String, IconData, String, VoidCallback?)> _toolList() {
    final en = _entry;
    return [
      if (_isMotion(en)) ('trim', CupertinoIcons.scissors, tr('Recortar'), null),
      ('crop', CupertinoIcons.crop, tr('Encuadre'), null),
      ('filters', CupertinoIcons.circle_lefthalf_fill, tr('Filtros'), null),
      ('adjust', CupertinoIcons.slider_horizontal_3, tr('Ajustes'), null),
      ('text', CupertinoIcons.textformat, tr('Texto'), () => _text()),
      ('draw', CupertinoIcons.scribble, tr('Dibujar'), null),
      ('emoji', CupertinoIcons.smiley, tr('Emoji'), _emoji),
      if (widget.chat?.stickers ?? true)
        ('sticker', CupertinoIcons.square_favorites_alt, tr('Stickers'), _sticker),
      if (en.item.isVideo && widget.allowCover) ('cover', CupertinoIcons.photo_on_rectangle, tr('Portada'), null),
      if (!en.item.isVideo && en.item.livePath != null && widget.allowMotion) ('motion', CupertinoIcons.circle_grid_hex_fill, tr('Movimiento'), null),
    ];
  }

  Widget _tools() => LayoutBuilder(builder: (context, box) {
    final tools = _toolList();
    const inset = 6.0;
    final room = math.max(1.0, box.maxWidth - inset * 2);
    final fits = room / tools.length >= 58;
    // Si no caben todas, la última visible queda a medias para indicar que hay más.
    final visible = math.max(1, (room / 62).floor()) + .5;
    final width = fits ? room / tools.length : (box.maxWidth - inset) / visible;
    Widget row = SingleChildScrollView(
      controller: _toolScroll,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: inset),
      child: Row(children: [
        for (final t in tools)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _busy
                ? null
                : () {
                    if (t.$4 != null) {
                      t.$4!();
                    } else {
                      setState(() => _panel = _panel == t.$1 ? '' : t.$1);
                    }
                  },
            child: SizedBox(
              width: width,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _round(t.$2, active: _panel == t.$1, size: 42),
                  const SizedBox(height: 5),
                  Text(t.$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TxDark.body(11, weight: FontWeight.w600, color: _panel == t.$1 ? Colors.white : const Color(0xFFD4D4D8))),
                ]),
              ),
            ),
          ),
      ]),
    );
    if (fits) return row;
    return ListenableBuilder(
      listenable: _toolScroll,
      child: row,
      builder: (context, child) {
        final p = _toolScroll.hasClients && _toolScroll.position.hasContentDimensions ? _toolScroll.position : null;
        final left = p != null && p.extentBefore > 2;
        final right = p == null || p.extentAfter > 2;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            colors: [left ? Colors.transparent : Colors.white, Colors.white, Colors.white, right ? Colors.transparent : Colors.white],
            stops: const [0, .08, .9, 1],
          ).createShader(rect),
          child: child,
        );
      },
    );
  });

  Widget _panelCard() {
    return Padding(
      key: ValueKey(_panel),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: _surface(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _icon(CupertinoIcons.chevron_down, tr('Cerrar'), () => setState(() => _panel = '')),
            ),
          ),
          _panelView(),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final en = _entry;
    final pad = MediaQuery.paddingOf(context);
    return TxDark.scope(
      context,
      PopScope(
        canPop: !_busy,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: Tx.immersive,
          child: Scaffold(
            backgroundColor: Colors.black,
            resizeToAvoidBottomInset: false,
            body: Padding(
              padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom),
              child: Column(children: [
                Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    en.failed
                        ? Center(child: Text(tr('No se pudo abrir este archivo.'), style: TxDark.body(15)))
                        : en.size == null
                            ? const Center(child: CupertinoActivityIndicator(color: Colors.white))
                            : Center(
                                child: AspectRatio(
                                  aspectRatio: _aspectOf(en),
                                  child: FittedBox(
                                    fit: BoxFit.contain,
                                    child: _canvas(Size(360, 360 / _aspectOf(en))),
                                  ),
                                ),
                              ),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 8,
                      child: Row(children: [
                        _surface(radius: 21, child: _icon(CupertinoIcons.xmark, tr('Cancelar'), _busy ? null : () => Navigator.pop(context))),
                        Expanded(
                          child: _entries.length > 1
                              ? Center(
                                  child: _surface(
                                    radius: 16,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    child: Text('${_index + 1}/${_entries.length}', style: TxDark.body(13, weight: FontWeight.w700, color: Colors.white)),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        _surface(
                          radius: 21,
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            _icon(CupertinoIcons.arrow_uturn_left, tr('Deshacer'), !_busy && en.undo.isNotEmpty ? _undo : null),
                            _icon(CupertinoIcons.refresh, tr('Restablecer'), !_busy && _changed(en) ? _reset : null),
                            _icon(CupertinoIcons.ellipsis, tr('Más opciones'), !_busy && _initialized ? _menu : null),
                          ]),
                        ),
                      ]),
                    ),
                  ]),
                ),
                if (_entries.length > 1 && _panel.isEmpty)
                  SizedBox(
                    height: 58,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      itemCount: _entries.length,
                      itemBuilder: (context, i) {
                        final item = _entries[i];
                        final thumb = item.item.isVideo ? item.thumb : item.item.path;
                        return GestureDetector(
                          onTap: _busy || i == _index ? null : () => _activate(i),
                          child: AnimatedContainer(
                            duration: _motionTime,
                            width: 46,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: TxDark.surface3,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: i == _index ? Tx.purple500 : Colors.transparent, width: 2),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: thumb == null ? const SizedBox.shrink() : Image.file(File(thumb), fit: BoxFit.cover, cacheWidth: 150),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (_busy)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(children: [
                      LinearProgressIndicator(
                        value: (_progress ?? 0) > 0 ? _progress : null,
                        color: Tx.purple500,
                        backgroundColor: Colors.white12,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      Row(children: [
                        Expanded(child: Text(tr('Preparando el contenido…'), style: TxDark.body(13, color: TxDark.muted))),
                        TextButton(onPressed: _cancelExport, child: Text(tr('Cancelar'), style: TxDark.body(14, weight: FontWeight.w600, color: Colors.white))),
                      ]),
                    ]),
                  )
                else ...[
                  AnimatedSize(
                    duration: _motionTime == Duration.zero ? const Duration(milliseconds: 1) : _motionTime,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: AnimatedSwitcher(
                      duration: _motionTime,
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(anim), child: child),
                      ),
                      layoutBuilder: (current, previous) => Stack(alignment: Alignment.bottomCenter, children: [
                        for (final p in previous) Positioned(left: 0, right: 0, bottom: 0, child: IgnorePointer(child: p)),
                        if (current != null) current,
                      ]),
                      child: _panel.isEmpty ? const SizedBox(key: ValueKey(''), width: double.infinity) : _panelCard(),
                    ),
                  ),
                  _tools(),
                  _sendRow(),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawPainter extends CustomPainter {
  _DrawPainter(this.strokes);
  final List<_Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width * size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final first = Offset(s.points.first.dx * size.width, s.points.first.dy * size.height);
      if (s.points.length == 1) {
        canvas.drawCircle(first, paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(first.dx, first.dy);
      for (final p in s.points.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DrawPainter oldDelegate) => true;
}

/// Libera el controlador cuando el diálogo termina de cerrarse.
class _DisposeWithDialog extends StatefulWidget {
  const _DisposeWithDialog({required this.controller, required this.child});
  final TextEditingController controller;
  final Widget child;

  @override
  State<_DisposeWithDialog> createState() => _DisposeWithDialogState();
}

class _DisposeWithDialogState extends State<_DisposeWithDialog> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
