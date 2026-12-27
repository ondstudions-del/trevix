import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/appearance.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';

/// Contenido oculto convertido en pequeñas partículas tomadas del propio contenido.
/// Cada partícula flota suavemente; al tocarlo se dispersan y muestran el contenido.
class ParticleReveal extends StatefulWidget {
  const ParticleReveal({super.key, required this.child, required this.onReveal, this.revision});

  final Widget child;
  final VoidCallback onReveal;
  final Object? revision;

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

  void _syncMotion() {
    if (!mounted) return;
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
      _particles = const [];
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

  Future<void> _capture() async {
    if (!mounted || _revealing) return;
    if (_capturing) {
      _pending = true;
      return;
    }
    final box = _shot.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.attached || !box.hasSize || box.size.isEmpty) return;
    _capturing = true;
    ui.Image? image;
    try {
      final size = box.size;
      final ratio = math.min(1.0, 700 / math.max(size.width, size.height));
      image = await box.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      if (!mounted || data == null || _revealing) return;
      final w = image.width;
      final h = image.height;
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final candidates = <int>[];
      for (var i = 0; i < w * h; i++) {
        if (bytes[i * 4 + 3] > 70) candidates.add(i);
      }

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
      });
      _syncMotion();
    } catch (_) {
      // El contenido permanece oculto si no se puede capturar.
    } finally {
      image?.dispose();
      _capturing = false;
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
