import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:trevix_video/trevix_video.dart';
import 'package:video_player/video_player.dart';

import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/media.dart' show FittedVideo, StableSafeArea, clockText;

/// Resultado del editor de duración antes de publicar un video.
class TrimmedVideo {
  const TrimmedVideo({required this.path, required this.seconds});

  final String path;
  final double seconds;
}

/// Recorta el inicio y el final del video; el usuario elige el tramo y confirma.
Future<TrimmedVideo?> trimVideoForPublish(BuildContext context, String path, {required double seconds, int? maxSeconds}) {
  return Navigator.of(context).push<TrimmedVideo>(
    CupertinoPageRoute(
      fullscreenDialog: true,
      builder: (_) => VideoTrimScreen(path: path, seconds: seconds, maxSeconds: maxSeconds),
    ),
  );
}

class VideoTrimScreen extends StatefulWidget {
  const VideoTrimScreen({super.key, required this.path, required this.seconds, this.maxSeconds});

  final String path;
  final double seconds;
  final int? maxSeconds;

  @override
  State<VideoTrimScreen> createState() => _VideoTrimScreenState();
}

class _VideoTrimScreenState extends State<VideoTrimScreen> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.path));
  late double _start;
  late double _end;
  bool _ready = false;
  bool _busy = false;
  double? _progress;
  Timer? _tick;

  double get _total => widget.seconds.clamp(0.2, 3600);
  double get _minSpan => 0.5;
  double get _maxSpan {
    final cap = widget.maxSeconds;
    if (cap == null || cap <= 0) return _total;
    return math.min(_total, cap.toDouble());
  }

  @override
  void initState() {
    super.initState();
    _start = 0;
    _end = math.min(_total, _maxSpan);
    _c.initialize().then((_) {
      if (!mounted) return;
      _c.setLooping(false);
      setState(() => _ready = true);
      _playRange();
    }).catchError((_) {
      if (mounted) setState(() => _ready = false);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _c.dispose();
    super.dispose();
  }

  Future<void> _playRange() async {
    if (!_c.value.isInitialized) return;
    await _c.seekTo(Duration(milliseconds: (_start * 1000).round()));
    await _c.play();
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (!mounted || !_c.value.isInitialized) return;
      final pos = _c.value.position.inMilliseconds / 1000;
      if (pos >= _end - 0.04) {
        _c.pause();
        _tick?.cancel();
      }
      setState(() {});
    });
  }

  void _setRange(double start, double end) {
    var s = start.clamp(0.0, _total - _minSpan);
    var e = end.clamp(s + _minSpan, _total);
    if (e - s > _maxSpan) {
      // Mantener el extremo que el usuario acaba de mover: acortar el otro.
      if ((start - _start).abs() >= (end - _end).abs()) {
        e = s + _maxSpan;
      } else {
        s = e - _maxSpan;
      }
    }
    setState(() {
      _start = s.clamp(0.0, _total - _minSpan);
      _end = e.clamp(_start + _minSpan, _total);
    });
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final full = (_start <= 0.05 && _end >= _total - 0.05);
    if (full) {
      Navigator.pop(context, TrimmedVideo(path: widget.path, seconds: _total));
      return;
    }
    setState(() {
      _busy = true;
      _progress = 0;
    });
    await _c.pause();
    try {
      final dir = await getTemporaryDirectory();
      final out = '${dir.path}/trim_${DateTime.now().microsecondsSinceEpoch}.mp4';
      final startMs = (_start * 1000).round();
      final endMs = (_end * 1000).round();
      final job = VideoRenderJob(input: widget.path, output: out, startMs: startMs, endMs: endMs, keepAudio: true, maxWidth: 1080);
      Timer? progress;
      progress = Timer.periodic(const Duration(milliseconds: 200), (_) async {
        final p = await TrevixVideo.progress();
        if (p != null && mounted) setState(() => _progress = p);
      });
      final path = await TrevixVideo.render(job);
      progress.cancel();
      if (!mounted) return;
      Navigator.pop(context, TrimmedVideo(path: path, seconds: _end - _start));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = null;
      });
      toast(context, tr('No se pudo recortar el video. Inténtalo de nuevo.'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final span = _end - _start;
    final pos = _ready ? (_c.value.position.inMilliseconds / 1000).clamp(_start, _end) : _start;
    return TxDark.scope(
      context,
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: Tx.immersive,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: StableSafeArea(
            child: Column(children: [
              Row(children: [
                CupertinoButton(
                  padding: const EdgeInsets.all(12),
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 26),
                ),
                Expanded(
                  child: Text(tr('Recortar video'), textAlign: TextAlign.center, style: TxDark.display(17, weight: FontWeight.w700)),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  onPressed: _busy ? null : _confirm,
                  child: Text(tr('Listo'), style: TxDark.body(16, weight: FontWeight.w800, color: Tx.purple500)),
                ),
              ]),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (!_ready || _busy) return;
                    if (_c.value.isPlaying) {
                      _c.pause();
                      _tick?.cancel();
                    } else {
                      _playRange();
                    }
                  },
                  child: _ready
                      ? FittedVideo(controller: _c)
                      : const Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 14)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(children: [
                  Text(clockText(span.round()), style: TxDark.body(14, weight: FontWeight.w700)),
                  const Spacer(),
                  Text(
                    '${clockText(_start.round())} – ${clockText(_end.round())}',
                    style: TxDark.body(13, color: Colors.white70),
                  ),
                ]),
              ),
              if (widget.maxSeconds != null && _total > widget.maxSeconds!)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Text(
                    tr('Máximo {max}. Arrastra los extremos para elegir el tramo.', {'max': clockText(widget.maxSeconds!)}),
                    style: TxDark.body(12.5, color: Colors.white60),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Column(children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 10),
                      activeTrackColor: Tx.purple500,
                      inactiveTrackColor: Colors.white24,
                      overlayColor: Tx.alpha(Tx.purple500, .2),
                      thumbColor: Colors.white,
                    ),
                    child: RangeSlider(
                      values: RangeValues(_start, _end),
                      min: 0,
                      max: _total,
                      divisions: math.max(1, (_total * 10).round()),
                      onChanged: _busy
                          ? null
                          : (v) {
                              _setRange(v.start, v.end);
                            },
                      onChangeEnd: (_) => _playRange(),
                    ),
                  ),
                  LinearProgressIndicator(
                    value: _total <= 0 ? 0 : (pos - _start) / math.max(0.01, span),
                    backgroundColor: Colors.white12,
                    color: Colors.white54,
                    minHeight: 2,
                  ),
                ]),
              ),
              if (_busy)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(children: [
                    LinearProgressIndicator(value: _progress, color: Tx.purple500, backgroundColor: Colors.white12),
                    const SizedBox(height: 8),
                    Text(tr('Recortando…'), style: TxDark.body(13, color: Colors.white70)),
                  ]),
                )
              else
                const SizedBox(height: 12),
            ]),
          ),
        ),
      ),
    );
  }
}
