import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trevix_video/trevix_video.dart';
import 'package:video_player/video_player.dart';

import '../../core/audio.dart';
import '../../core/chat_media.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/video_render.dart' show renderDir, renderWithProgress;
import '../../core/video_tools.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/media.dart' show FittedVideo, KeyboardLift, StableSafeArea;
import '../../widgets/story_layers.dart' show filtered, storyFilterMatrix;
import 'photo_editor.dart' show ViewChip;
import '../../widgets/emoji_text.dart';

/// Un video del chat puede durar lo que sea mientras pese hasta 1 GB (el servidor lo vuelve a comprobar). Al recortarlo,
/// el tramo elegido dura como máximo 5 minutos, como en WhatsApp.
const chatVideoMaxBytes = 1024 * 1024 * 1024;
const chatVideoMaxSeconds = 300;

/// Los de visualización única se abren en memoria: más chicos.
const chatViewOnceVideoMaxBytes = 128 * 1024 * 1024;

/// Video listo para enviar: [viewSeconds] null = normal, 0 = una vez, 3/5/10 = segundos.
class PreparedVideo {
  PreparedVideo({required this.path, this.viewSeconds, this.caption = '', this.seconds = 0, this.width = 0, this.height = 0, this.poster});

  final String path;
  final int? viewSeconds;
  final String caption;
  final int seconds;
  final int width;
  final int height;
  final String? poster;
}

/// Revisa el video elegido y abre el editor estilo WhatsApp iOS (recorte hasta 5 min, proporción, filtros y letras).
Future<PreparedVideo?> prepareVideo(BuildContext context, String path, {List<int> viewSeconds = const [0, 3, 5, 10]}) async {
  final info = await VideoTools.info(path);
  if (!context.mounted) return null;
  return push<PreparedVideo>(context, SendVideoScreen(path: path, info: info, viewSeconds: viewSeconds), fullscreen: true);
}

class _VideoTextLayer {
  _VideoTextLayer({
    required this.text,
    this.x = 0.5,
    this.y = 0.5,
    this.color = Colors.white,
    this.pill = true,
  });

  String text;
  double x;
  double y;
  Color color;
  bool pill;
}

const _videoFilters = <(String?, String)>[
  (null, 'Original'),
  ('vivid', 'Vívido'),
  ('warm', 'Cálido'),
  ('cool', 'Frío'),
  ('mono', 'B&N'),
  ('vintage', 'Vintage'),
  ('dramatic', 'Cine'),
  ('noir', 'Noir'),
  ('smooth', 'Suave'),
  ('neon', 'Neón'),
];

const _textPalette = <Color>[
  Colors.white,
  Color(0xFF09090B),
  Color(0xFFF43F5E),
  Color(0xFFF59E0B),
  Color(0xFF10B981),
  Color(0xFF22D3EE),
  Color(0xFF3B82F6),
  Color(0xFF8B5CF6),
];

enum _VideoTool { none, trim, filter }

class SendVideoScreen extends StatefulWidget {
  const SendVideoScreen({super.key, required this.path, required this.info, this.viewSeconds = const [0, 3, 5, 10]});

  final String path;
  final VideoInfo info;
  final List<int> viewSeconds;

  @override
  State<SendVideoScreen> createState() => _SendVideoScreenState();
}

class _SendVideoScreenState extends State<SendVideoScreen> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.path));
  final _caption = EmojiEditingController();
  int? _view;
  bool _busy = false;
  double? _renderProgress;
  _VideoTool _tool = _VideoTool.none;
  double _totalSec = 0;
  double _trimStart = 0;
  double _trimEnd = 0;
  double? _aspectRatio;
  String? _filter;
  final List<_VideoTextLayer> _texts = [];

  bool get _hasEdits =>
      _trimStart > 0.1 ||
      (_totalSec > 0 && _trimEnd < _totalSec - 0.1) ||
      _aspectRatio != null ||
      _filter != null ||
      _texts.isNotEmpty;

  void _onTick() {
    if (!_c.value.isInitialized || _trimEnd <= 0) return;
    final pos = _c.value.position.inMilliseconds / 1000.0;
    if (pos >= _trimEnd || pos < _trimStart - 0.15) {
      _c.seekTo(Duration(milliseconds: (_trimStart * 1000).round()));
    }
  }

  @override
  void initState() {
    super.initState();
    songPlayer.pause();
    _c.initialize().then((_) {
      if (!mounted) return;
      _totalSec = (_c.value.duration.inMilliseconds / 1000.0).clamp(0.0, 3600.0);
      _trimStart = 0;
      _trimEnd = _totalSec;
      _c.addListener(_onTick);
      _c.setLooping(true);
      _c.play();
      setState(() {});
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _c.removeListener(_onTick);
    _c.dispose();
    _caption.dispose();
    super.dispose();
  }

  Future<String> _renderTextPng(String path, _VideoTextLayer layer) async {
    final tp = TextPainter(
      text: TextSpan(
        text: layer.text,
        style: TextStyle(
          color: layer.color,
          fontSize: 54,
          fontWeight: FontWeight.w800,
          shadows: layer.pill ? null : const [Shadow(color: Color(0xCC000000), blurRadius: 10, offset: Offset(0, 2))],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 860);
    final padX = layer.pill ? 36.0 : 14.0;
    final padY = layer.pill ? 22.0 : 10.0;
    final w = (tp.width + padX * 2).ceil().clamp(64, 960);
    final h = (tp.height + padY * 2).ceil().clamp(64, 600);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    if (layer.pill) {
      final bg = layer.color == const Color(0xFF09090B) ? Colors.white.withAlpha(235) : Colors.black.withAlpha(185);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), const Radius.circular(28)),
        Paint()..color = bg,
      );
    }
    tp.paint(canvas, Offset(padX, padY));
    final img = await rec.endRecording().toImage(w, h);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    return path;
  }

  Future<void> _openTextEditor({_VideoTextLayer? existing}) async {
    final ctrl = EmojiEditingController(text: existing?.text ?? '');
    Color color = existing?.color ?? Colors.white;
    bool pill = existing?.pill ?? true;
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141418),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Text(existing == null ? tr('Añadir texto') : tr('Editar texto'), style: TxDark.display(17, weight: FontWeight.w700)),
              const Spacer(),
              if (existing != null)
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () {
                    setState(() => _texts.remove(existing));
                    Navigator.pop(ctx, false);
                  },
                  child: const Icon(CupertinoIcons.trash, color: Tx.danger, size: 20),
                ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('Listo'), style: TxDark.body(15, weight: FontWeight.w700, color: Tx.accent)),
              ),
            ]),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLength: 120,
              maxLines: 3,
              minLines: 1,
              textAlign: TextAlign.center,
              style: TxDark.body(18, weight: FontWeight.w700, color: color),
              decoration: InputDecoration(
                counterText: '',
                hintText: tr('Escribe algo sobre el video…'),
                hintStyle: TxDark.body(16, color: Colors.white54),
                filled: true,
                fillColor: Colors.white.withAlpha(20),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              GestureDetector(
                onTap: () => setS(() => pill = !pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: pill ? Colors.white : Colors.white.withAlpha(26),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text('Aa', style: TxDark.body(14, weight: FontWeight.w800, color: pill ? Colors.black : Colors.white)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final c in _textPalette)
                        GestureDetector(
                          onTap: () => setS(() => color = c),
                          child: Container(
                            width: 28,
                            height: 28,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(color: color == c ? Tx.accent : Colors.white54, width: color == c ? 2.5 : 1),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    final text = ctrl.text.trim();
    ctrl.dispose();
    if (res != true || !mounted) return;
    setState(() {
      if (existing != null) {
        if (text.isEmpty) {
          _texts.remove(existing);
        } else {
          existing
            ..text = text
            ..color = color
            ..pill = pill;
        }
      } else if (text.isNotEmpty) {
        _texts.add(_VideoTextLayer(text: text, color: color, pill: pill));
      }
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    final span = _trimEnd > _trimStart ? (_trimEnd - _trimStart) : (widget.info.seconds ?? 0);
    setState(() {
      _busy = true;
      _renderProgress = _hasEdits ? 0 : null;
    });
    await _c.pause();

    String sendPath = widget.path;
    int sendW = widget.info.width;
    int sendH = widget.info.height;
    double sendSec = span;

    try {
      if (_hasEdits) {
        final dir = await renderDir('chat_vid');
        final outPath = '${dir.path}/edited.mp4';
        final overlays = <VideoOverlay>[];
        for (var i = 0; i < _texts.length; i++) {
          final t = _texts[i];
          final png = await _renderTextPng('${dir.path}/txt_$i.png', t);
          overlays.add(VideoOverlay(png, [OverlayKey(0, x: t.x, y: t.y, width: 0.72)]));
        }
        final job = VideoRenderJob(
          input: widget.path,
          output: outPath,
          startMs: (_trimStart * 1000).round(),
          endMs: _trimEnd > _trimStart ? (_trimEnd * 1000).round() : null,
          aspect: _aspectRatio,
          maxWidth: 1080,
          colorMatrix: storyFilterMatrix(_filter),
          overlays: overlays,
          keepAudio: true,
        );
        sendPath = await renderWithProgress(job, (p) {
          if (mounted) setState(() => _renderProgress = p.clamp(0.0, 1.0));
        });
        final outInfo = await VideoTools.info(sendPath);
        if (outInfo.width > 0) sendW = outInfo.width;
        if (outInfo.height > 0) sendH = outInfo.height;
        if (outInfo.seconds != null && outInfo.seconds! > 0) sendSec = outInfo.seconds!;
      }

      final size = await File(sendPath).length();
      if (!mounted) return;
      final maxBytes = _view != null ? chatViewOnceVideoMaxBytes : chatVideoMaxBytes;
      if (size > maxBytes) {
        toast(
          context,
          _view == null
              ? tr('El video pesa {size} MB y el máximo es 1 GB. Recórtalo para enviarlo.', {'size': (size / 1048576).round()})
              : tr('El video pesa {size} MB y el máximo es {max} MB.', {
                  'size': (size / 1048576).round(),
                  'max': maxBytes ~/ 1048576,
                }),
          error: true,
        );
        setState(() {
          _busy = false;
          _renderProgress = null;
        });
        return;
      }

      final poster = _view == null ? await VideoTools.poster(sendPath, sendSec) : null;
      if (!mounted) return;
      Navigator.of(context).pop(PreparedVideo(
        path: sendPath,
        viewSeconds: _view,
        caption: _view == null ? _caption.text.trim() : '',
        seconds: sendSec.round(),
        width: sendW,
        height: sendH,
        poster: poster,
      ));
    } catch (e) {
      if (!mounted) return;
      toastError(context, e);
      setState(() {
        _busy = false;
        _renderProgress = null;
      });
    }
  }

  Widget _toolButton({required IconData icon, required bool active, required VoidCallback onTap, String? tooltip}) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          margin: const EdgeInsets.only(left: 8),
          decoration: BoxDecoration(
            color: active ? Tx.purple : Colors.white.withAlpha(32),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = <int?>[null, ...widget.viewSeconds];
    final span = _trimEnd > _trimStart ? (_trimEnd - _trimStart) : (widget.info.seconds ?? 0);
    return TxDark.scope(
      context,
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: Tx.immersive,
        child: Scaffold(
          backgroundColor: Colors.black,
          resizeToAvoidBottomInset: false,
          body: StableSafeArea(
            child: Stack(children: [
              Column(children: [
                // Barra superior estilo WhatsApp iOS: cerrar + duración + recortar/proporción + filtros + letras
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
                  child: Row(children: [
                    CupertinoButton(
                      padding: const EdgeInsets.all(10),
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 25),
                    ),
                    if (_totalSec > 0 || widget.info.seconds != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(28),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(clock(span), style: TxDark.body(13, weight: FontWeight.w700)),
                      ),
                    const Spacer(),
                    _toolButton(
                      icon: CupertinoIcons.scissors,
                      active: _tool == _VideoTool.trim || _aspectRatio != null || _trimStart > 0.1 || (_totalSec > 0 && _trimEnd < _totalSec - 0.1),
                      tooltip: tr('Recortar y proporción'),
                      onTap: () => setState(() => _tool = _tool == _VideoTool.trim ? _VideoTool.none : _VideoTool.trim),
                    ),
                    _toolButton(
                      icon: CupertinoIcons.sparkles,
                      active: _tool == _VideoTool.filter || _filter != null,
                      tooltip: tr('Filtros'),
                      onTap: () => setState(() => _tool = _tool == _VideoTool.filter ? _VideoTool.none : _VideoTool.filter),
                    ),
                    _toolButton(
                      icon: CupertinoIcons.textformat,
                      active: _texts.isNotEmpty,
                      tooltip: tr('Texto'),
                      onTap: () => _openTextEditor(),
                    ),
                  ]),
                ),
                // Vista previa del video con filtro y capas de texto arrastrables
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      Widget video = _c.value.isInitialized
                          ? (_aspectRatio == null
                              ? FittedVideo(controller: _c)
                              : Center(
                                  child: AspectRatio(
                                    aspectRatio: _aspectRatio!,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: FittedBox(
                                        fit: BoxFit.cover,
                                        child: SizedBox(
                                          width: _c.value.size.width,
                                          height: _c.value.size.height,
                                          child: VideoPlayer(_c),
                                        ),
                                      ),
                                    ),
                                  ),
                                ))
                          : const Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 14));
                      video = filtered(_filter, video);
                      return Stack(fit: StackFit.expand, children: [
                        GestureDetector(
                          onTap: () => _c.value.isPlaying ? _c.pause() : _c.play(),
                          child: video,
                        ),
                        for (final layer in _texts)
                          Positioned(
                            left: (layer.x * box.maxWidth - 110).clamp(8.0, math.max(8.0, box.maxWidth - 228)),
                            top: (layer.y * box.maxHeight - 28).clamp(8.0, math.max(8.0, box.maxHeight - 64)),
                            child: GestureDetector(
                              onTap: () => _openTextEditor(existing: layer),
                              onPanUpdate: (d) => setState(() {
                                layer.x = ((layer.x * box.maxWidth + d.delta.dx) / box.maxWidth).clamp(0.12, 0.88);
                                layer.y = ((layer.y * box.maxHeight + d.delta.dy) / box.maxHeight).clamp(0.1, 0.9);
                              }),
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 220),
                                padding: EdgeInsets.symmetric(horizontal: layer.pill ? 14 : 6, vertical: layer.pill ? 7 : 4),
                                decoration: layer.pill
                                    ? BoxDecoration(
                                        color: layer.color == const Color(0xFF09090B) ? Colors.white.withAlpha(235) : Colors.black.withAlpha(185),
                                        borderRadius: BorderRadius.circular(14),
                                      )
                                    : null,
                                child: TxEmojiText(
                                  layer.text,
                                  textAlign: TextAlign.center,
                                  style: TxDark.body(17, weight: FontWeight.w800, color: layer.color).copyWith(
                                    shadows: layer.pill ? null : const [Shadow(color: Color(0xCC000000), blurRadius: 8)],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ]);
                    },
                  ),
                ),
                // Panel de Recortar + Proporción
                if (_tool == _VideoTool.trim)
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                    color: Colors.black.withAlpha(200),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final r in const <(String, double?)>[
                              ('Original', null),
                              ('1:1', 1.0),
                              ('4:5', 4 / 5),
                              ('9:16', 9 / 16),
                              ('16:9', 16 / 9),
                            ])
                              ViewChip(
                                label: r.$1 == 'Original' ? tr('Original') : r.$1,
                                icon: CupertinoIcons.crop,
                                selected: _aspectRatio == r.$2,
                                onTap: () => setState(() => _aspectRatio = r.$2),
                              ),
                          ],
                        ),
                      ),
                      if (_totalSec > 1) ...[
                        const SizedBox(height: 6),
                        Row(children: [
                          Text(clock(_trimStart), style: TxDark.body(12, color: Colors.white70)),
                          Expanded(
                            child: RangeSlider(
                              values: RangeValues(_trimStart.clamp(0, _totalSec), _trimEnd.clamp(0, _totalSec)),
                              min: 0,
                              max: _totalSec,
                              activeColor: Tx.accent,
                              inactiveColor: Colors.white24,
                              onChanged: (v) {
                                var start = v.start;
                                var end = v.end;
                                if (end - start < 1.0) return;
                                if (end - start > chatVideoMaxSeconds) {
                                  if ((start - _trimStart).abs() > 0.01) {
                                    end = math.min(_totalSec, start + chatVideoMaxSeconds);
                                  } else {
                                    start = math.max(0, end - chatVideoMaxSeconds);
                                  }
                                }
                                setState(() {
                                  _trimStart = start;
                                  _trimEnd = end;
                                });
                                _c.seekTo(Duration(milliseconds: (start * 1000).round()));
                              },
                            ),
                          ),
                          Text(clock(_trimEnd), style: TxDark.body(12, color: Colors.white70)),
                        ]),
                      ],
                    ]),
                  ),
                // Panel de Filtros
                if (_tool == _VideoTool.filter)
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    color: Colors.black.withAlpha(200),
                    child: SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final f in _videoFilters)
                            ViewChip(
                              label: tr(f.$2),
                              icon: f.$1 == null ? null : CupertinoIcons.sparkles,
                              selected: _filter == f.$1,
                              onTap: () => setState(() => _filter = f.$1),
                            ),
                        ],
                      ),
                    ),
                  ),
                KeyboardLift(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final o in options)
                            ViewChip(
                              label: o == null ? tr('Normal') : (o == 0 ? tr('1 vez') : '$o s'),
                              icon: o == null ? null : (o == 0 ? CupertinoIcons.eye : CupertinoIcons.timer),
                              selected: _view == o,
                              onTap: () => setState(() => _view = o),
                            ),
                        ],
                      ),
                    ),
                    if (_view != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                        child: Text(
                          _view == 0 ? tr('Se podrá ver una sola vez.') : tr('Se podrá ver una vez durante {n} segundos.', {'n': _view}),
                          style: TxDark.body(12.5, color: Colors.white70),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _caption,
                            enabled: _view == null,
                            maxLength: 500,
                            minLines: 1,
                            maxLines: 3,
                            style: TxDark.body(15),
                            cursorColor: Colors.white,
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: _view == null ? tr('Añade un comentario…') : tr('Sin comentario en videos de una vez'),
                              hintStyle: TxDark.body(15, color: Colors.white54),
                              filled: true,
                              fillColor: Colors.white.withAlpha(30),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _send,
                          child: Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(gradient: Tx.brand, shape: BoxShape.circle),
                            child: _busy
                                ? const Center(child: CupertinoActivityIndicator(color: Colors.white))
                                : const Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 22),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ]),
              if (_busy && _renderProgress != null)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withAlpha(170),
                    alignment: Alignment.center,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                      decoration: BoxDecoration(
                        color: const Color(0xFF18181D),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const CupertinoActivityIndicator(color: Colors.white, radius: 14),
                        const SizedBox(height: 12),
                        Text(
                          tr('Procesando video… {p}%', {'p': (_renderProgress! * 100).round()}),
                          style: TxDark.body(14, weight: FontWeight.w600),
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Reproductor a pantalla completa de un video del chat (de internet o ya descifrado en el teléfono).
class ChatVideoScreen extends StatefulWidget {
  const ChatVideoScreen({super.key, this.url, this.file});

  final String? url;
  final File? file;

  @override
  State<ChatVideoScreen> createState() => _ChatVideoScreenState();
}

class _ChatVideoScreenState extends State<ChatVideoScreen> {
  late final VideoPlayerController _c =
      widget.file != null ? VideoPlayerController.file(widget.file!) : VideoPlayerController.networkUrl(Uri.parse(widget.url!));
  bool _failed = false;
  final _zoom = TransformationController();
  bool _zoomed = false;

  /// Sin ampliar, el video vuelve exactamente al centro y a su tamaño.
  void _settle() {
    final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
    if (!zoomed) _zoom.value = Matrix4.identity();
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.primaryFocus?.unfocus();
    songPlayer.pause();
    _c.addListener(_tick);
    _c.initialize().then((_) {
      if (mounted) _c.play();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    final total = v.duration.inMilliseconds;
    return TxDark.scope(
      context,
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: Tx.immersive,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: Scaffold(
          backgroundColor: Colors.black,
          resizeToAvoidBottomInset: false,
          body: SizedBox.expand(child: Stack(children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => v.isPlaying ? _c.pause() : _c.play(),
                child: _failed
                    ? Center(child: Text(tr('No se pudo reproducir el video.'), style: TxDark.body(15)))
                    : v.isInitialized
                        ? InteractiveViewer(
                            transformationController: _zoom,
                            minScale: 1,
                            maxScale: 4,
                            panEnabled: _zoomed,
                            onInteractionEnd: (_) => _settle(),
                            child: FittedVideo(controller: _c),
                          )
                        : const Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 14)),
              ),
            ),
            if (v.isInitialized && !v.isPlaying)
              const IgnorePointer(child: Center(child: Icon(CupertinoIcons.play_circle_fill, color: Colors.white70, size: 72))),
            SafeArea(
              child: CupertinoButton(
                padding: const EdgeInsets.all(14),
                onPressed: () => Navigator.of(context).pop(),
                child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 26),
              ),
            ),
            if (v.isInitialized)
              Positioned(
                left: 16,
                right: 16,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    Text(clock(v.position.inMilliseconds / 1000), style: TxDark.body(12.5, weight: FontWeight.w600)),
                    Expanded(
                      child: Slider(
                        value: total > 0 ? (v.position.inMilliseconds / total).clamp(0.0, 1.0).toDouble() : 0,
                        activeColor: Colors.white,
                        inactiveColor: Colors.white24,
                        onChanged: total > 0 ? (x) => _c.seekTo(Duration(milliseconds: (x * total).round())) : null,
                      ),
                    ),
                    Text(clock(total / 1000), style: TxDark.body(12.5, weight: FontWeight.w600)),
                  ]),
                ),
              ),
          ])),
        ),
        ),
      ),
    );
  }
}

/// Video dentro de la burbuja: miniatura con el botón de reproducir y la duración. Los cifrados se descargan y
/// descifran al tocarlos (y quedan en la caché del teléfono).
class ChatVideoTile extends StatefulWidget {
  const ChatVideoTile({super.key, required this.message});

  final Message message;

  @override
  State<ChatVideoTile> createState() => _ChatVideoTileState();
}

class _ChatVideoTileState extends State<ChatVideoTile> {
  bool _loading = false;

  Future<void> _open() async {
    final m = widget.message;
    final local = m.localPath;
    if (local != null) {
      final f = File(local);
      if (await f.exists()) {
        if (!mounted) return;
        pushFade(context, ChatVideoScreen(file: f));
        return;
      }
    }
    final video = m.video;
    if (video != null) {
      final url = video.url;
      if (url.startsWith('file:')) {
        pushFade(context, ChatVideoScreen(file: File(Uri.parse(url).toFilePath(windows: Platform.isWindows))));
        return;
      }
      pushFade(context, ChatVideoScreen(url: url));
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final file = await ChatMedia.load(m);
      if (mounted) pushFade(context, ChatVideoScreen(file: file));
    } catch (_) {
      if (mounted) toast(context, tr('No se pudo abrir el video.'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final video = m.video;
    final p = m.payload;
    final aspect = (video?.aspect ?? p?.aspect ?? 9 / 16).clamp(.56, 1.8).toDouble();
    const width = 220.0;
    final seconds = video?.duration ?? p?.duration ?? 0;
    final thumb = p?.thumb;
    Widget cover;
    final localPoster = m.localPosterPath;
    // No usar existsSync aquí: bloquea el hilo UI (ANR) al reconstruir la lista.
    if (localPoster != null && localPoster.isNotEmpty) {
      cover = Image.file(
        File(localPoster),
        fit: BoxFit.cover,
        width: width,
        height: width / aspect,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => video?.posterUrl != null
            ? NetImage(video!.posterUrl, fit: BoxFit.cover, width: width, height: width / aspect)
            : Container(width: width, height: width / aspect, color: const Color(0xFF1C1C1F)),
      );
    } else if (video?.posterUrl != null) {
      cover = NetImage(video!.posterUrl, fit: BoxFit.cover, width: width, height: width / aspect);
    } else if (thumb != null) {
      cover = Image.memory(thumb, fit: BoxFit.cover, width: width, height: width / aspect, gaplessPlayback: true);
    } else {
      cover = Container(width: width, height: width / aspect, color: const Color(0xFF1C1C1F));
    }
    return GestureDetector(
      onTap: _open,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          width: width,
          height: width / aspect,
          child: Stack(fit: StackFit.expand, children: [
            cover,
            Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(120)),
                child: _loading ? const CupertinoActivityIndicator(color: Colors.white) : const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 24),
              ),
            ),
            if (seconds > 0)
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(10)),
                  child: Text(clock(seconds), style: TxDark.body(11.5, weight: FontWeight.w600)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
