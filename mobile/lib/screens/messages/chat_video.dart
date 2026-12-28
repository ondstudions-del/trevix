import 'dart:async';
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
import '../../core/network.dart';
import '../../core/theme.dart';
import '../../core/video_render.dart' show renderDir, renderWithProgress;
import '../../core/video_tools.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/media.dart' show FittedVideo, KeyboardLift, StableSafeArea, releaseVideo;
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

/// Los videos cifrados más grandes se descargan solo al tocarlos.
const chatVideoAutoDownloadBytes = 20 * 1024 * 1024;

/// Segundos que dura el video de un mensaje.
int chatVideoSeconds(Message m) {
  final d = m.video?.duration ?? m.payload?.duration ?? 0;
  return d > 0 ? d : (m.file?.duration ?? 0);
}

int chatVideoBytes(Message m) {
  final s = (m.payload?.file?['s'] as num?)?.toInt() ?? 0;
  return s > 0 ? s : (m.file?.size ?? 0);
}

double? _knownAspect(Message m) {
  final v = m.video;
  if (v != null) return (v.width ?? 0) > 0 && (v.height ?? 0) > 0 ? v.aspect : ChatVideoAutoplay.aspects[m.mediaKey];
  return m.payload?.aspect ?? ChatVideoAutoplay.aspects[m.mediaKey];
}

double chatVideoAspect(Message m) => _knownAspect(m) ?? 9 / 16;

/// Tamaño del video en la burbuja: los horizontales ocupan el ancho disponible y los verticales limitan su alto.
Size chatVideoSize(double aspect, double maxWidth) {
  final a = (aspect.isFinite && aspect > 0 ? aspect : 9 / 16).clamp(.56, 1.9).toDouble();
  final limit = math.min(maxWidth, 300.0);
  final maxHeight = math.min(380.0, math.max(240.0, limit * 1.35));
  var w = limit;
  var h = w / a;
  if (h > maxHeight) {
    w = math.max(math.min(limit, 210.0), maxHeight * a);
    h = w / a;
    if (h > maxHeight * 1.15) h = maxHeight * 1.15;
  }
  h = math.max(h, math.min(120.0, w));
  return Size(w, h);
}

/// Archivo local del video si ya está en el teléfono.
Future<File?> chatVideoLocal(Message m) async {
  try {
    final local = m.localPath;
    if (local != null) {
      final f = File(local);
      if (await f.exists()) return f;
    }
    final url = m.video?.url;
    if (url != null && url.startsWith('file:')) {
      final f = File(Uri.parse(url).toFilePath(windows: Platform.isWindows));
      if (await f.exists()) return f;
    }
    if (m.id <= 0) return null;
    final hit = url != null
        ? await ChatMedia.cached(m.conversationId, m.id, key: m.mediaKey, exts: {
            ChatMedia.extFor(m.video?.mime ?? 'video/mp4'),
            'mp4',
            'mov',
            'webm',
          })
        : await ChatMedia.cachedOf(m);
    if (hit != null) m.localPath = hit.path;
    return hit;
  } catch (_) {
    return null;
  }
}

/// Descarga el video del mensaje y lo deja en la caché.
Future<File> chatVideoFile(Message m) async {
  final local = await chatVideoLocal(m);
  if (local != null) return local;
  final key = m.mediaKey;
  final f = await ChatMedia.load(m);
  if (m.mediaKey == key) m.localPath = f.path;
  return f;
}

/// Reproductor de un video del chat: usa el archivo local o lo lee de internet sin descargarlo.
Future<VideoPlayerController> chatVideoController(Message m, {bool mix = false}) async {
  final options = VideoPlayerOptions(mixWithOthers: mix);
  final local = await chatVideoLocal(m);
  if (local != null) return VideoPlayerController.file(local, videoPlayerOptions: options);
  final url = m.video?.url;
  if (url != null && url.isNotEmpty && !url.startsWith('file:')) {
    return VideoPlayerController.networkUrl(Uri.parse(url), videoPlayerOptions: options);
  }
  final f = await chatVideoFile(m);
  return VideoPlayerController.file(f, videoPlayerOptions: options);
}

/// Portada de un video del chat.
class ChatVideoCover extends StatelessWidget {
  const ChatVideoCover({super.key, required this.message, this.fit = BoxFit.cover});

  final Message message;
  final BoxFit fit;

  static final _thumbs = Expando<Uint8List>();

  @override
  Widget build(BuildContext context) {
    final m = message;
    const blank = ColoredBox(color: Color(0xFF1C1C1F));
    final poster = m.video?.posterUrl;
    Widget remote() {
      if (poster != null && poster.isNotEmpty) return NetImage(poster, fit: fit);
      final p = m.payload;
      final thumb = p == null ? null : (_thumbs[p] ??= p.thumb);
      if (thumb != null) return Image.memory(thumb, fit: fit, gaplessPlayback: true, errorBuilder: (_, __, ___) => blank);
      return blank;
    }

    final local = m.localPosterPath;
    if (local != null && local.isNotEmpty) {
      // Sin existsSync: bloquea el hilo de la interfaz al reconstruir la lista.
      return Image.file(File(local), fit: fit, gaplessPlayback: true, errorBuilder: (_, __, ___) => remote());
    }
    return remote();
  }
}

/// Coordina la reproducción automática de los videos del chat: como mucho dos a la vez y sin sonido.
class ChatVideoAutoplay with WidgetsBindingObserver {
  ChatVideoAutoplay._();

  static final instance = ChatVideoAutoplay._();
  static const limit = 2;

  /// Proporción y posición conocidas de cada video mientras la app está abierta.
  static final aspects = <String, double>{};
  static final positions = <String, Duration>{};

  final _tiles = <_ChatVideoTileState>{};
  bool _scheduled = false;
  bool _foreground = true;
  bool _downloading = false;
  final _failedDownloads = <String>{};

  bool get enabled => _foreground && !DataSaver.instance.active;

  void _add(_ChatVideoTileState t) {
    if (_tiles.isEmpty) {
      final state = WidgetsBinding.instance.lifecycleState;
      _foreground = state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
      WidgetsBinding.instance.addObserver(this);
      DataSaver.instance.addListener(schedule);
    }
    _tiles.add(t);
    schedule();
  }

  void _remove(_ChatVideoTileState t) {
    _tiles.remove(t);
    if (_tiles.isEmpty) {
      WidgetsBinding.instance.removeObserver(this);
      DataSaver.instance.removeListener(schedule);
    } else {
      schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void schedule() {
    if (_scheduled || _tiles.isEmpty) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _sync();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _sync() {
    final on = enabled;
    final visible = <(_ChatVideoTileState, double)>[];
    if (on) {
      for (final t in _tiles) {
        final seen = t._visibility();
        if (seen >= .5) visible.add((t, seen));
      }
      visible.sort((a, b) => b.$2.compareTo(a.$2));
    }
    final chosen = <_ChatVideoTileState>{};
    for (final (t, _) in visible) {
      if (chosen.length >= limit) break;
      if (t._canAutoplay) chosen.add(t);
    }
    if (on && !_downloading && NetworkStatus.instance.online) {
      for (final (t, _) in visible) {
        if (t._wantsAutoDownload && !_failedDownloads.contains(t._key)) {
          unawaited(_download(t));
          break;
        }
      }
    }
    for (final t in _tiles.toList()) {
      t._setActive(chosen.contains(t));
    }
  }

  Future<void> _download(_ChatVideoTileState t) async {
    _downloading = true;
    final key = t._key;
    final ok = await t._fetch(auto: true);
    if (!ok) _failedDownloads.add(key);
    _downloading = false;
    schedule();
  }

  /// Mantiene la posición al volver del visor.
  void remember(Message m, Duration at) {
    positions[m.mediaKey] = at;
    for (final t in _tiles) {
      if (t._key == m.mediaKey) t._seekTo(at);
    }
  }
}

/// Lo que la burbuja entrega al abrir el visor.
typedef ChatVideoOpener = void Function(Message message, Duration position, Rect? origin);

/// Video dentro de la burbuja, reproducido en bucle y sin sonido mientras está a la vista.
class ChatVideoTile extends StatefulWidget {
  const ChatVideoTile({
    super.key,
    required this.message,
    required this.size,
    required this.radius,
    this.onOpen,
  });

  final Message message;
  final Size size;
  final BorderRadius radius;
  final ChatVideoOpener? onOpen;

  @override
  State<ChatVideoTile> createState() => _ChatVideoTileState();
}

class _ChatVideoTileState extends State<ChatVideoTile> {
  VideoPlayerController? _c;
  ScrollPosition? _scroll;
  ModalRoute<Object?>? _route;
  late String _key;
  bool _active = false;
  bool _starting = false;
  bool _broken = false;
  bool _checked = false;
  bool _missing = false;
  bool _loading = false;
  bool _tickerOn = true;

  Message get _m => widget.message;
  bool get _pending => _m.pending || _m.failed || _m.id <= 0;
  bool get _encrypted => _m.video == null;
  bool get _routeCurrent => (_route?.isCurrent ?? true) && _tickerOn;

  bool get _canAutoplay => !_pending && !_broken && _checked && !_missing;

  bool get _wantsAutoDownload {
    if (_pending || !_missing || _loading) return false;
    final bytes = chatVideoBytes(_m);
    return bytes > 0 && bytes <= chatVideoAutoDownloadBytes;
  }

  @override
  void initState() {
    super.initState();
    _key = _m.mediaKey;
    ChatVideoAutoplay.instance._add(this);
    _check();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _tickerOn = TickerMode.of(context);
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position != _scroll) {
      _scroll?.removeListener(ChatVideoAutoplay.instance.schedule);
      _scroll = position?..addListener(ChatVideoAutoplay.instance.schedule);
    }
    ChatVideoAutoplay.instance.schedule();
  }

  @override
  void didUpdateWidget(covariant ChatVideoTile old) {
    super.didUpdateWidget(old);
    final next = _m.mediaKey;
    if (next != _key || old.message.id != _m.id) {
      _drop();
      _key = next;
      _broken = false;
      _checked = false;
      _missing = false;
      _loading = false;
      _active = false;
      _check();
    } else if (_missing && _m.localPath != null) {
      _missing = false;
    }
    ChatVideoAutoplay.instance.schedule();
  }

  Future<void> _check() async {
    final key = _key;
    if (_pending || !_encrypted) {
      _checked = true;
      return;
    }
    final local = await chatVideoLocal(_m);
    if (!mounted || key != _key) return;
    setState(() {
      _checked = true;
      _missing = local == null;
    });
    ChatVideoAutoplay.instance.schedule();
  }

  Future<bool> _fetch({bool auto = false}) async {
    if (_loading || !mounted) return false;
    final key = _key;
    setState(() => _loading = true);
    try {
      await chatVideoFile(_m);
      if (!mounted || key != _key) return true;
      setState(() {
        _missing = false;
        _loading = false;
      });
      ChatVideoAutoplay.instance.schedule();
      return true;
    } catch (_) {
      if (mounted && key == _key) {
        setState(() => _loading = false);
        if (!auto) toast(context, tr('No se pudo abrir el video.'), error: true);
      }
      return false;
    }
  }

  double _visibility() {
    if (!mounted || !_routeCurrent) return 0;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || box.size.height <= 0) return 0;
    final top = box.localToGlobal(Offset.zero).dy;
    final height = box.size.height;
    var minY = 0.0;
    var maxY = MediaQuery.sizeOf(context).height;
    final viewport = _scroll?.context.notificationContext?.findRenderObject();
    if (viewport is RenderBox && viewport.attached && viewport.hasSize) {
      minY = math.max(0, viewport.localToGlobal(Offset.zero).dy);
      maxY = math.min(maxY, minY + viewport.size.height);
    }
    final seen = (math.min(top + height, maxY) - math.max(top, minY)).clamp(0.0, height);
    // Desempata: a igual visibilidad, gana el más cercano al centro.
    final center = (minY + maxY) / 2;
    final off = ((top + height / 2) - center).abs() / math.max(1, maxY - minY);
    final ratio = seen / height;
    return ratio < .5 ? 0 : ratio + (1 - off.clamp(0.0, 1.0)) * .01;
  }

  void _seekTo(Duration at) {
    final c = _c;
    if (c != null && c.value.isInitialized) c.seekTo(at);
  }

  void _drop() {
    final c = _c;
    if (c == null) return;
    if (c.value.isInitialized) ChatVideoAutoplay.positions[_key] = c.value.position;
    _c = null;
    releaseVideo(c);
  }

  void _setActive(bool active) {
    if (!mounted || _active == active) return;
    _active = active;
    if (active) {
      _start();
      return;
    }
    // Fuera de los dos activos se libera el reproductor; la posición queda guardada.
    _drop();
    setState(() {});
  }

  Future<void> _start() async {
    final existing = _c;
    if (existing != null && existing.value.isInitialized) {
      existing.play();
      setState(() {});
      return;
    }
    if (_starting) return;
    _starting = true;
    final key = _key;
    VideoPlayerController? c;
    try {
      c = await chatVideoController(_m, mix: true);
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      final at = ChatVideoAutoplay.positions[key];
      if (at != null && at > Duration.zero && at < c.value.duration) await c.seekTo(at);
      if (!mounted || key != _key || !_active) {
        releaseVideo(c);
        return;
      }
      final size = c.value.size;
      if (size.width > 0 && size.height > 0) ChatVideoAutoplay.aspects[key] = size.width / size.height;
      _c = c;
      await c.play();
    } catch (_) {
      if (c != null) {
        if (identical(_c, c)) _c = null;
        releaseVideo(c);
      }
      if (key == _key) {
        _broken = true;
        _active = false;
      }
    } finally {
      _starting = false;
      if (mounted) {
        setState(() {});
        if (_c == null && _active) _start();
      }
    }
  }

  void _open() {
    if (_pending) return;
    if (_missing) {
      if (!_loading) _fetch();
      return;
    }
    final c = _c;
    final at = c != null && c.value.isInitialized ? c.value.position : Duration.zero;
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    widget.onOpen?.call(_m, at, origin);
  }

  @override
  void dispose() {
    _scroll?.removeListener(ChatVideoAutoplay.instance.schedule);
    ChatVideoAutoplay.instance._remove(this);
    _drop();
    super.dispose();
  }

  Widget _badge(Widget child) => Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(130)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final c = _c;
    final playing = _active && c != null && c.value.isInitialized;
    final seconds = chatVideoSeconds(m);
    final progress = m.uploadProgress;
    Widget? center;
    if (m.pending) {
      center = _badge(SizedBox(
        width: 34,
        height: 34,
        child: CircularProgressIndicator(
          value: progress == null || progress <= 0 ? null : progress.clamp(0.02, 1.0),
          strokeWidth: 2.6,
          color: Colors.white,
          backgroundColor: Colors.white24,
        ),
      ));
    } else if (m.failed) {
      center = _badge(const Icon(CupertinoIcons.exclamationmark, color: Colors.white, size: 22));
    } else if (_loading || (!_checked && _encrypted)) {
      center = _loading ? _badge(const CupertinoActivityIndicator(color: Colors.white)) : null;
    } else if (_missing) {
      final bytes = chatVideoBytes(m);
      center = Column(mainAxisSize: MainAxisSize.min, children: [
        _badge(const Icon(CupertinoIcons.arrow_down, color: Colors.white, size: 22)),
        if (bytes > 0) ...[
          const SizedBox(height: 6),
          _pill(Text(fileSize(bytes), style: TxDark.body(11, weight: FontWeight.w600, color: Colors.white))),
        ],
      ]);
    } else if (!playing && !(_active && _starting)) {
      center = _badge(const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 22));
    }

    return Semantics(
      button: true,
      label: _missing ? tr('Descargar video') : tr('Video'),
      child: GestureDetector(
        onTap: _open,
        child: ClipRRect(
          borderRadius: widget.radius,
          child: SizedBox.fromSize(
            size: widget.size,
            child: Stack(fit: StackFit.expand, children: [
              ChatVideoCover(message: m),
              if (playing)
                FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: c.value.size.width > 0 ? c.value.size.width : 9,
                    height: c.value.size.height > 0 ? c.value.size.height : 16,
                    child: VideoPlayer(c),
                  ),
                ),
              Center(child: center),
              Positioned(
                left: 8,
                top: 8,
                child: _pill(Row(mainAxisSize: MainAxisSize.min, children: [
                  if (seconds > 0 || playing)
                    playing
                        ? ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: c,
                            builder: (_, v, __) {
                              final left = (v.duration - v.position).inMilliseconds / 1000;
                              return Text(clock(left.clamp(0, double.infinity).ceil()), style: _pillText);
                            },
                          )
                        : Text(clock(seconds), style: _pillText),
                  if (seconds > 0 || playing) const SizedBox(width: 4),
                  const Icon(CupertinoIcons.speaker_slash_fill, size: 12, color: Colors.white),
                ])),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static TextStyle get _pillText => TxDark.body(11, weight: FontWeight.w600, color: Colors.white);

  Widget _pill(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(10)),
        child: child,
      );
}
