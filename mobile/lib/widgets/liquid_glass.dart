import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../core/appearance.dart';
import '../core/theme.dart';
import 'liquid_refraction.dart';

/// Vidrio líquido TREVIX: el contenido de detrás sigue reconociéndose a través del cristal.
ImageFilter liquidGlassFilter({double sigma = 10}) {
  // Un desenfoque muy alto aplana el fondo y hace que el cristal parezca sólido.
  final clear = math.min(sigma, 10.0) * (Appearance.instance.highContrast ? 1.0 : .8);
  return ImageFilter.compose(
    outer: ImageFilter.blur(sigmaX: clear, sigmaY: clear, tileMode: TileMode.mirror),
    inner: const ColorFilter.matrix(<double>[
      1.28, -0.12, -0.12, 0, 0,
      -0.1, 1.26, -0.1, 0, 0,
      -0.1, -0.1, 1.32, 0, 0,
      0, 0, 0, 1, 0,
    ]),
  );
}

/// Cristal líquido propio: centro transparente, bordes curvos con reflejos y grosor de lente.
class LiquidGlassPane extends StatelessWidget {
  const LiquidGlassPane({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.sigma = 10,
    this.padding,
    this.rimTop = true,
    this.rim = true,
    this.refraction = false,
    this.backdrop = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double sigma;
  final EdgeInsetsGeometry? padding;
  /// El menú superior lo apaga para que no quede una raya bajo la barra de estado.
  final bool rimTop;
  final bool rim;
  final bool refraction;

  /// Las listas largas pintan el cristal sin filtrar el fondo en cada elemento.
  final bool backdrop;

  @override
  Widget build(BuildContext context) {
    final dark = Tx.isDark;
    final contrast = Appearance.instance.highContrast;
    final content = padding == null ? child : Padding(padding: padding!, child: child);
    final surface = CustomPaint(
      painter: _GlassLensPainter(radius: borderRadius, dark: dark, contrast: contrast),
      foregroundPainter: rim ? _GlassRimPainter(radius: borderRadius, dark: dark, rimTop: rimTop) : null,
      child: LiquidGlassScope(child: content),
    );
    if (!backdrop) return surface;
    final filter = liquidGlassFilter(sigma: sigma);
    return ClipRRect(
      borderRadius: borderRadius,
      child: refraction
          ? LiquidRefraction(radius: borderRadius, fallback: filter, enabled: !contrast, child: surface)
          : BackdropFilter(filter: filter, child: surface),
    );
  }
}

class _GlassLensPainter extends CustomPainter {
  const _GlassLensPainter({required this.radius, required this.dark, required this.contrast});

  final BorderRadius radius;
  final bool dark;
  final bool contrast;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shape = radius.toRRect(rect);
    canvas.save();
    canvas.clipRRect(shape);

    if (contrast) {
      canvas.drawRect(rect, Paint()..color = Tx.alpha(Tx.surface1, .88));
      canvas.restore();
      return;
    }

    // La luz se concentra en los bordes; el centro queda casi transparente.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .28, .55, .82, 1],
          colors: [
            Tx.alpha(Colors.white, dark ? .09 : .22),
            Tx.alpha(Colors.white, dark ? .015 : .04),
            Tx.alpha(Colors.white, 0),
            Tx.alpha(Colors.white, dark ? .01 : .025),
            Tx.alpha(Colors.white, dark ? .06 : .16),
          ],
        ).createShader(rect),
    );

    // Grosor interior de la lente, difuminado hacia dentro.
    final thickness = math.min(7.0, size.shortestSide * .16);
    canvas.drawRRect(
      shape.inflate(thickness * .35),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, thickness * .55)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .35, .65, 1],
          colors: [
            Tx.alpha(Colors.white, dark ? .34 : .75),
            Tx.alpha(Colors.white, dark ? .02 : .08),
            Tx.alpha(Colors.white, dark ? .02 : .08),
            Tx.alpha(Colors.white, dark ? .24 : .55),
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassLensPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.dark != dark || oldDelegate.contrast != contrast;
}

class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({required this.radius, required this.dark, required this.rimTop});

  final BorderRadius radius;
  final bool dark;
  final bool rimTop;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect).deflate(0.65);
    if (!rimTop) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 1.4, size.width, size.height));
    }
    if (!dark) {
      // Define el contorno sobre fondos claros sin rellenar el cristal.
      canvas.drawRRect(
        radius.toRRect(rect).deflate(.3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6
          ..color = Tx.alpha(Tx.text, .13),
      );
    }
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0, .22, .48, .72, 1],
        colors: [
          Tx.alpha(Colors.white, dark ? .88 : 1),
          Tx.alpha(Colors.white, dark ? .20 : .45),
          Tx.alpha(Tx.purple500, dark ? .12 : .16),
          Tx.alpha(Tx.cyan, dark ? .16 : .20),
          Tx.alpha(Colors.white, dark ? .70 : .95),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, rim);
    if (!rimTop) canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassRimPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.dark != dark || oldDelegate.rimTop != rimTop;
}

/// Vidrio líquido en botones, chips y secciones. Apagado, deja el hijo tal cual.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.sigma = 10,
    this.rim = true,
    this.rimTop = true,
    this.force = false,
    this.refraction = false,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double sigma;
  final bool rim;
  final bool rimTop;
  final bool force;
  final bool refraction;

  static bool get enabled => Appearance.instance.liquidGlass;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LiquidGlassPane(
      borderRadius: borderRadius ?? BorderRadius.zero,
      sigma: sigma,
      padding: padding,
      rimTop: rimTop,
      rim: rim,
      refraction: refraction,
      child: child,
    );
  }
}

/// Respuesta elástica de una gota de vidrio al tocarla.
class LiquidGlassPress extends StatefulWidget {
  const LiquidGlassPress({super.key, required this.child, this.compress = false, this.enabled = true});

  final Widget child;
  final bool compress;
  final bool enabled;

  @override
  State<LiquidGlassPress> createState() => _LiquidGlassPressState();
}

class _LiquidGlassPressState extends State<LiquidGlassPress> with TickerProviderStateMixin {
  late final AnimationController _press = AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _x = AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _y = AnimationController.unbounded(vsync: this, value: 0);
  late final Listenable _motion = Listenable.merge([_press, _x, _y]);
  int? _pointer;
  Offset _start = Offset.zero;
  Offset _touch = Offset.zero;

  static const _downSpring = SpringDescription(mass: 1, stiffness: 420, damping: 30);
  static const _upSpring = SpringDescription(mass: 1, stiffness: 280, damping: 17);

  void _to(AnimationController c, double target, SpringDescription spring) {
    c.animateWith(SpringSimulation(spring, c.value, target, c.velocity,
        tolerance: const Tolerance(distance: .001, velocity: .01)));
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || !widget.enabled) return;
    _pointer = e.pointer;
    _start = e.position;
    _touch = e.localPosition;
    _to(_press, 1, _downSpring);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.position - _start;
    if (d.distance > 36) {
      _release();
      return;
    }
    _touch = e.localPosition;
    _x.value = d.dx * .18;
    _y.value = d.dy * .18;
  }

  void _release() {
    if (_pointer == null) return;
    _pointer = null;
    _to(_press, 0, _upSpring);
    _to(_x, 0, _upSpring);
    _to(_y, 0, _upSpring);
  }

  @override
  void dispose() {
    _press.dispose();
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || Appearance.instance.reduceMotion || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    final glass = Appearance.instance.liquidGlass;
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: (e) {
        if (e.pointer == _pointer) _release();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _release();
      },
      child: AnimatedBuilder(
        animation: _motion,
        child: widget.child,
        builder: (context, child) {
          final p = _press.value;
          final compress = widget.compress || !glass;
          final sx = compress ? 1 - .035 * p : 1 + .10 * p;
          final sy = compress ? 1 - .045 * p : 1 + .075 * p;
          final stretch = glass ? (_x.value.abs() / 180).clamp(0.0, .04) : 0.0;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translateByDouble(glass ? _x.value : 0, glass ? _y.value : 0, 0, 1)
              ..scaleByDouble(sx + stretch, sy - stretch * .5, 1, 1),
            child: CustomPaint(
              foregroundPainter: glass && !Appearance.instance.highContrast
                  ? _TouchLightPainter(position: _touch, intensity: p.clamp(0.0, 1.0))
                  : null,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Reflejo suave bajo el dedo; desaparece al soltar.
class _TouchLightPainter extends CustomPainter {
  const _TouchLightPainter({required this.position, required this.intensity});

  final Offset position;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= .001 || size.isEmpty) return;
    final rect = Offset.zero & size;
    final radius = math.min(size.shortestSide / 2, Tx.radiusXl);
    final light = math.max(28.0, size.shortestSide * .9);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Tx.alpha(Colors.white, (Tx.isDark ? .16 : .28) * intensity),
            Tx.alpha(Colors.white, 0),
          ],
        ).createShader(Rect.fromCircle(center: position, radius: light)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TouchLightPainter oldDelegate) =>
      oldDelegate.position != position || oldDelegate.intensity != intensity;
}

/// Franja de barra. Con liquid glass deja ver el contenido de detrás.
class GlassStrip extends StatelessWidget {
  const GlassStrip({super.key, required this.child, this.topBorder = true});

  final Widget child;
  final bool topBorder;

  @override
  Widget build(BuildContext context) {
    if (!Appearance.instance.liquidGlass) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Tx.surface1,
          border: topBorder ? Border(top: BorderSide(color: Tx.border)) : null,
        ),
        child: child,
      );
    }
    return LiquidGlassPane(sigma: 10, child: child);
  }
}
