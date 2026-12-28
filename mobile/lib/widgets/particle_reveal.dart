import 'dart:async';
import 'dart:typed_data';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/appearance.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';
import '../core/theme.dart';

/// Contenido oculto convertido en pequeñas partículas tomadas del propio contenido.
/// Cada partícula flota suavemente; al tocarlo se dispersan y muestran el contenido.
class ParticleReveal extends StatefulWidget {
  const ParticleReveal({
    super.key,
    required this.child,
    required this.onReveal,
    this.revision,
    this.fallbackText = '',
    this.fallbackImages = const [],
  });

  final Widget child;
  final VoidCallback onReveal;
  final Object? revision;

  /// Datos para generar las partículas si no se puede capturar el contenido.
  final String fallbackText;
  final List<String> fallbackImages;

  @override
  State<ParticleReveal> createState() => _ParticleRevealState();
}

class _Particle {
  const _Particle(this.origin, this.position, this.color, this.radius, this.angle);
  final Offset origin;
  final Offset position;
  final Color color;
  final double radius;
  final double angle;
}

class _ParticleRevealState extends State<ParticleReveal> with TickerProviderStateMixin, WidgetsBindingObserver {
  final _shot = GlobalKey();
  late final AnimationController _revealController =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final AnimationController _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));
  final List<ScrollPosition> _scrolls = [];
  Timer? _visibilityTimer;
  bool _reduced = false;
  bool _foreground = true;
  List<_Particle> _particles = const [];
  Size _capturedSize = Size.zero;
  bool _capturing = false;
  bool _pending = false;
  bool _revealing = false;
  final List<Timer> _timers = [];
  int _generation = 0;
  bool _wasVisible = false;
  bool _usingFallback = false;
  int _retries = 0;
  int _tick = 0;
  int? _images;
  bool _captureScheduled = false;

  /// Las capturas de varias publicaciones se hacen una detrás de otra.
  static Future<void>? _queue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
    // Comprueba si la publicación sigue en pantalla sin repintar el contenido.
    _visibilityTimer = Timer.periodic(const Duration(milliseconds: 400), (_) => _syncMotion());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Appearance.motionReduced(context);
    for (final s in _scrolls) {
      s.removeListener(_syncMotion);
    }
    _scrolls.clear();
    context.visitAncestorElements((e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final position = (e.state as ScrollableState).position;
        position.addListener(_syncMotion);
        _scrolls.add(position);
      }
      return true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncMotion());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncMotion();
  }

  bool _visible() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final rect = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    return rect.overlaps(screen);
  }

  int _imageState() {
    var count = 0;
    var hash = 0;
    void visit(RenderObject r) {
      if (r is RenderImage) {
        count++;
        hash = Object.hash(hash, r.image == null ? 0 : 1);
      }
      r.visitChildren(visit);
    }
    final root = _shot.currentContext?.findRenderObject();
    if (root != null) visit(root);
    return Object.hash(count, hash);
  }

  void _checkCapture() {
    if (!mounted || _revealing || !_foreground) return;
    final visible = _visible();
    if (!visible) {
      _wasVisible = false;
      return;
    }
    final entered = !_wasVisible;
    _wasVisible = true;
    if (entered) _retries = 0;
    _tick++;
    if (_capturing) return;
    final images = _imageState();
    final changed = _images != null && images != _images;
    if ((entered && (_particles.isEmpty || _usingFallback)) || changed) {
      if (_captureScheduled) return;
      _captureScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _captureScheduled = false;
        _capture();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    } else if ((_particles.isEmpty || _usingFallback) && _retries < 6 && _tick % 3 == 0) {
      _retries++;
      _capture();
    }
  }

  void _syncMotion() {
    if (!mounted) return;
    _checkCapture();
    final route = ModalRoute.of(context);
    final run = !_reduced &&
        _foreground &&
        !_revealing &&
        _particles.isNotEmpty &&
        TickerMode.valuesOf(context).enabled &&
        (route == null || route.isCurrent) &&
        _visible();
    if (run) {
      if (!_drift.isAnimating) _drift.repeat();
    } else if (_drift.isAnimating) {
      _drift.stop();
    }
  }

  void _schedule() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
    // Las imágenes y las fuentes pueden terminar de cargar después del primer cuadro.
    for (final ms in const [350, 1000, 2200, 4500]) {
      _timers.add(Timer(Duration(milliseconds: ms), _capture));
    }
  }

  @override
  void didUpdateWidget(covariant ParticleReveal old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) {
      _generation++;
      _particles = const [];
      _capturedSize = Size.zero;
      _usingFallback = false;
      _retries = 0;
      _images = null;
      _schedule();
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _visibilityTimer?.cancel();
    for (final s in _scrolls) {
      s.removeListener(_syncMotion);
    }
    WidgetsBinding.instance.removeObserver(this);
    _drift.dispose();
    _revealController.dispose();
    super.dispose();
  }

  Future<ui.Image?> _loadImage(String url) async {
    if (url.isEmpty) return null;
    final completer = Completer<ui.Image?>();
    ImageStream? stream;
    ImageStreamListener? listener;
    try {
      final local = url.startsWith('file:') || url.startsWith('/') || (url.length > 2 && url[1] == ':');
      final ImageProvider provider = local
          ? FileImage(File(url.startsWith('file:') ? Uri.parse(url).toFilePath(windows: Platform.isWindows) : url))
          : CachedNetworkImageProvider(url);
      stream = ResizeImage(provider, width: 400).resolve(ImageConfiguration.empty);
      listener = ImageStreamListener(
        (info, _) {
          if (!completer.isCompleted) {
            completer.complete(info.image.clone());
          }
          info.dispose();
        },
        onError: (_, __) {
          if (!completer.isCompleted) completer.complete(null);
        },
      );
      stream.addListener(listener);
      return await completer.future.timeout(const Duration(seconds: 3), onTimeout: () => null);
    } catch (_) {
      return null;
    } finally {
      if (stream != null && listener != null) stream.removeListener(listener);
    }
  }

  InlineSpan _plainSpan(InlineSpan span) {
    if (span is WidgetSpan) return const TextSpan(text: ' ');
    if (span is TextSpan) {
      return TextSpan(
        text: span.text,
        style: span.style,
        children: span.children?.map(_plainSpan).toList(),
      );
    }
    return span;
  }

  /// Dibuja el texto y las imágenes fuera de pantalla, sin mostrar el contenido original.
  Future<ui.Image?> _fallbackImage(RenderBox root, Size size, double ratio) async {
    final entries = <_FallbackEntry>[];
    final owned = <ui.Image>[];
    ui.Picture? picture;

    Rect? rectOf(RenderObject? r) {
      if (r is! RenderBox || !r.attached || !r.hasSize || r.size.isEmpty) return null;
      try {
        return MatrixUtils.transformRect(r.getTransformTo(root), Offset.zero & r.size);
      } catch (_) {
        return null;
      }
    }

    try {
      final pending = <(Element, int)>[];
      final context = _shot.currentContext;
      if (context is Element) pending.add((context, -1));

      void collect(Element e) {
        final r = e is RenderObjectElement ? e.renderObject : null;
        if (r is RenderParagraph) {
          final rect = rectOf(r);
          if (rect != null) entries.add(_FallbackEntry(rect, text: _plainSpan(r.text), align: r.textAlign, maxLines: r.maxLines));
          e.visitChildElements(collect);
          return;
        }
        if (r is RenderImage) {
          final rect = rectOf(r);
          final img = r.image;
          if (rect != null && img != null) {
            final clone = img.clone();
            owned.add(clone);
            entries.add(_FallbackEntry(rect, image: clone, fit: r.fit ?? BoxFit.cover));
            return;
          }
        }
        if (e.widget.runtimeType.toString() == 'NetImage') {
          final rect = rectOf(e.findRenderObject());
          RenderImage? loaded;
          void find(RenderObject o) {
            if (o is RenderImage && o.image != null) loaded ??= o;
            o.visitChildren(find);
          }
          final ro = e.findRenderObject();
          if (ro != null) find(ro);
          if (loaded != null && rect != null) {
            final clone = loaded!.image!.clone();
            owned.add(clone);
            entries.add(_FallbackEntry(rect, image: clone, fit: loaded!.fit ?? BoxFit.cover));
            return;
          }
          if (rect != null) {
            final url = (e.widget as dynamic).url as String?;
            entries.add(_FallbackEntry(rect, url: url));
            return;
          }
        }
        if (r is RenderDecoratedBox) {
          final d = r.decoration;
          final rect = rectOf(r);
          if (rect != null && d is BoxDecoration && (d.color != null || d.gradient != null)) {
            entries.add(_FallbackEntry(rect, decoration: d));
          }
        }
        e.visitChildElements(collect);
      }

      if (pending.isNotEmpty) collect(pending.first.$1);

      final hasContent = entries.any((e) => e.text != null || e.image != null || e.url != null);
      if (!hasContent) {
        final left = size.width > 120 ? 60.0 : 0.0;
        final width = math.max(1.0, size.width - left - (left > 0 ? 16 : 0));
        var top = 8.0;
        if (widget.fallbackText.trim().isNotEmpty) {
          entries.add(_FallbackEntry(
            Rect.fromLTWH(left, top, width, math.max(1.0, size.height - top)),
            text: TextSpan(text: widget.fallbackText, style: Tx.body(16, color: Tx.text, height: 1.4)),
          ));
          final tp = TextPainter(
            text: entries.last.text,
            textDirection: TextDirection.ltr,
            maxLines: 10,
          )..layout(maxWidth: width);
          top += tp.height + 10;
          tp.dispose();
        }
        if (widget.fallbackImages.isNotEmpty && top < size.height) {
          final n = widget.fallbackImages.length;
          final h = (size.height - top) / n;
          for (var i = 0; i < n; i++) {
            entries.add(_FallbackEntry(Rect.fromLTWH(left, top + h * i, width, h), url: widget.fallbackImages[i]));
          }
        }
      }

      for (final e in entries) {
        if (e.url != null && e.image == null) {
          final img = await _loadImage(e.url!);
          if (img != null) {
            owned.add(img);
            e.image = img;
          }
        }
      }
      if (!mounted) return null;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(ratio);
      canvas.clipRect(Offset.zero & size);
      for (final e in entries) {
        canvas.save();
        canvas.clipRect(e.rect);
        if (e.decoration != null) {
          final painter = e.decoration!.createBoxPainter();
          painter.paint(canvas, e.rect.topLeft, ImageConfiguration(size: e.rect.size));
          painter.dispose();
        } else if (e.image != null) {
          paintImage(
            canvas: canvas,
            rect: e.rect,
            image: e.image!,
            fit: e.fit,
          );
          canvas.restore();
          canvas.save();
        } else if (e.url != null) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(e.rect, const Radius.circular(18)),
            Paint()..color = Tx.subtle,
          );
        } else if (e.text != null) {
          final tp = TextPainter(
            text: e.text,
            textAlign: e.align,
            textDirection: TextDirection.ltr,
            maxLines: e.maxLines,
          );
          try {
            tp.layout(maxWidth: math.max(1, e.rect.width));
            tp.paint(canvas, e.rect.topLeft);
          } finally {
            tp.dispose();
          }
        }
        canvas.restore();
      }
      picture = recorder.endRecording();
      return await picture.toImage(
        math.max(1, (size.width * ratio).ceil()),
        math.max(1, (size.height * ratio).ceil()),
      );
    } catch (_) {
      return null;
    } finally {
      picture?.dispose();
      for (final img in owned) {
        img.dispose();
      }
    }
  }

  Future<(ByteData?, List<int>)> _pixels(ui.Image? image) async {
    if (image == null) return (null, <int>[]);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) return (null, <int>[]);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final candidates = <int>[];
    for (var i = 0; i < image.width * image.height; i++) {
      if (bytes[i * 4 + 3] > 70) candidates.add(i);
    }
    return (data, candidates);
  }

  Future<void> _capture() async {
    if (!mounted || _revealing) return;
    if (_capturing) {
      _pending = true;
      return;
    }
    _capturing = true;
    final previous = _queue;
    final done = Completer<void>();
    _queue = done.future;
    ui.Image? image;
    try {
      if (previous != null) await previous;
      if (!mounted || _revealing) return;
      final box = _shot.currentContext?.findRenderObject();
      if (box is! RenderRepaintBoundary || !box.attached || !box.hasSize || box.size.isEmpty) return;
      final generation = _generation;
      final size = box.size;
      final ratio = math.min(1.0, 700 / math.max(size.width, size.height));
      _images = _imageState();
      ByteData? data;
      var candidates = <int>[];
      var fallback = false;
      try {
        image = await box.toImage(pixelRatio: ratio).timeout(const Duration(seconds: 3));
        (data, candidates) = await _pixels(image);
      } catch (_) {
        image?.dispose();
        image = null;
      }
      if (!mounted || _revealing) return;
      if (generation != _generation) {
        _pending = true;
        return;
      }
      if (candidates.isEmpty) {
        // Conserva las partículas válidas de una captura anterior.
        if (_particles.isNotEmpty && !_usingFallback && _capturedSize == size) return;
        image?.dispose();
        image = null;
        image = await _fallbackImage(box, size, ratio);
        (data, candidates) = await _pixels(image);
        fallback = true;
      }
      if (!mounted || _revealing) return;
      if (generation != _generation) {
        _pending = true;
        return;
      }
      if (image == null || data == null || candidates.isEmpty) return;
      final w = image.width;
      final h = image.height;
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

      final random = math.Random(17 + w * 31 + h);
      final limit = math.min(2200, math.max(180, (size.width * size.height / 18).round()));
      final count = math.min(limit, candidates.length);
      // Selección uniforme de píxeles del contenido.
      for (var i = 0; i < count; i++) {
        final j = i + random.nextInt(candidates.length - i);
        final tmp = candidates[i];
        candidates[i] = candidates[j];
        candidates[j] = tmp;
      }

      final sx = size.width / w;
      final sy = size.height / h;
      final dense = candidates.length > size.width * size.height * .35;
      final particles = <_Particle>[];
      double gauss() => (random.nextDouble() + random.nextDouble() + random.nextDouble() - 1.5) * 1.15;

      for (var i = 0; i < count; i++) {
        final index = candidates[i];
        final origin = Offset((index % w + random.nextDouble()) * sx, (index ~/ w + random.nextDouble()) * sy);
        // Desordena las letras conservando la zona y el color del contenido.
        final spreadX = dense ? 5.0 : 9.0;
        final spreadY = dense ? 5.0 : 5.5;
        final x = (origin.dx + gauss() * spreadX).clamp(1.0, math.max(1.0, size.width - 1)).toDouble();
        final y = (origin.dy + gauss() * spreadY).clamp(1.0, math.max(1.0, size.height - 1)).toDouble();
        final o = index * 4;
        particles.add(_Particle(
          origin,
          Offset(x, y),
          Color.fromARGB(255, bytes[o], bytes[o + 1], bytes[o + 2]),
          .55 + random.nextDouble() * .85,
          random.nextDouble() * math.pi * 2,
        ));
      }
      setState(() {
        _particles = particles;
        _capturedSize = size;
        _usingFallback = fallback;
      });
      _syncMotion();
    } catch (_) {
      // El contenido permanece oculto si no se puede capturar.
    } finally {
      image?.dispose();
      _capturing = false;
      if (identical(_queue, done.future)) _queue = null;
      done.complete();
      if (_pending && mounted) {
        _pending = false;
        WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    }
  }

  Future<void> _reveal() async {
    if (_revealing) return;
    _revealing = true;
    _drift.stop();
    TxHaptic.light();
    if (!Appearance.motionReduced(context)) {
      await _revealController.forward();
    }
    if (mounted) widget.onReveal();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('Mostrar contenido oculto'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _reveal,
        child: AnimatedBuilder(
          animation: _revealController,
          child: _SizeWatcher(
            onSize: (size) {
              if (_capturedSize != Size.zero && size != _capturedSize) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
              }
            },
            child: RepaintBoundary(
              key: _shot,
              child: ExcludeSemantics(child: IgnorePointer(child: widget.child)),
            ),
          ),
          builder: (context, child) {
            final t = Curves.easeInOutCubic.transform(_revealController.value);
            return Stack(clipBehavior: Clip.none, children: [
              _CaptureVisibility(opacity: t, child: child!),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _ParticlePainter(particles: _particles, progress: t, drift: _drift),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _FallbackEntry {
  _FallbackEntry(
    this.rect, {
    this.text,
    this.image,
    this.url,
    this.decoration,
    this.fit = BoxFit.cover,
    this.align = TextAlign.start,
    this.maxLines,
  });

  final Rect rect;
  final InlineSpan? text;
  ui.Image? image;
  final String? url;
  final BoxDecoration? decoration;
  final BoxFit fit;
  final TextAlign align;
  final int? maxLines;
}

/// Conserva el contenido pintado para poder capturarlo, sin mostrarlo.
class _CaptureVisibility extends SingleChildRenderObjectWidget {
  const _CaptureVisibility({required this.opacity, required super.child});
  final double opacity;

  @override
  _RenderCaptureVisibility createRenderObject(BuildContext context) => _RenderCaptureVisibility(opacity);

  @override
  void updateRenderObject(BuildContext context, _RenderCaptureVisibility renderObject) {
    if (renderObject.opacity != opacity) {
      renderObject.opacity = opacity;
      renderObject.markNeedsPaint();
    }
  }
}

class _RenderCaptureVisibility extends RenderProxyBox {
  _RenderCaptureVisibility(this.opacity);
  double opacity;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    layer = context.pushOpacity(
      offset,
      (opacity * 255).round().clamp(0, 255),
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: layer as OpacityLayer?,
    );
  }
}

class _SizeWatcher extends SingleChildRenderObjectWidget {
  const _SizeWatcher({required this.onSize, required super.child});
  final ValueChanged<Size> onSize;

  @override
  _RenderSizeWatcher createRenderObject(BuildContext context) => _RenderSizeWatcher(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderSizeWatcher renderObject) {
    renderObject.onSize = onSize;
  }
}

class _RenderSizeWatcher extends RenderProxyBox {
  _RenderSizeWatcher(this.onSize);
  ValueChanged<Size> onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter({required this.particles, required this.progress, required this.drift}) : super(repaint: drift);

  final List<_Particle> particles;
  final double progress;
  final Animation<double> drift;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;
    final alpha = (1 - progress).clamp(0.0, 1.0);
    if (alpha == 0) return;
    for (final p in particles) {
      final distance = progress * 22;
      final phase = drift.value * math.pi * 2;
      final wave = math.sin(phase + p.angle);
      final dx = math.sin(phase + p.angle) * 2.6 + math.cos(phase * 2 + p.angle * 3) * 1.1;
      final dy = math.cos(phase + p.angle * 2) * 2.4 + math.sin(phase * 3 + p.angle) * .8;
      final position = p.position +
          Offset(dx + math.cos(p.angle) * distance, dy + math.sin(p.angle) * distance - progress * 6);
      paint.color = p.color.withValues(alpha: alpha * (.82 + .14 * wave));
      canvas.drawCircle(position, p.radius * (1 - progress * .4), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter old) => old.particles != particles || old.progress != progress || old.drift != drift;
}
