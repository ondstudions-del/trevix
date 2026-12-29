import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../core/appearance.dart';
import '../core/theme.dart';
import 'liquid_refraction.dart';

/// Vidrio líquido TREVIX: el contenido de detrás sigue reconociéndose a través del cristal.
ImageFilter liquidGlassFilter({double sigma = 10, double? shift}) {
  // Solo un desenfoque ligero: el filtro compuesto anterior podía verse opaco en iPhone.
  var clear = math.min(sigma, 10.0) * (Appearance.instance.highContrast ? 1.0 : .35);
  if (!Appearance.instance.highContrast) {
    shift ??= Appearance.instance.glassShift;
    clear = shift < 0 ? clear + -shift * 13 : clear * (1 - .6 * shift);
  }
  return ImageFilter.blur(sigmaX: clear, sigmaY: clear);
}

/// Comparte una sola captura del fondo entre los cristales de una misma barra que no se superponen.
class LiquidGlassGroup extends StatelessWidget {
  const LiquidGlassGroup({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Appearance.instance.liquidGlass ? BackdropGroup(child: child) : child;
}

/// Cristal oscuro sobre fotos y videos, pensado para iconos y textos claros.
class MediaGlass extends StatelessWidget {
  const MediaGlass({super.key, required this.child, this.radius = 20, this.padding, this.opacity = .42});

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double opacity;

  @override
  Widget build(BuildContext context) => LiquidGlassPane(
        borderRadius: BorderRadius.circular(radius),
        sigma: 10,
        dark: true,
        fill: Tx.alpha(Colors.black, opacity),
        padding: padding,
        child: child,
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
    this.frosted = false,
    this.dark,
    this.fill,
    this.clarity,
  });

  /// Transparencia propia (vista previa de Apariencia); sin ella usa la elegida.
  final double? clarity;

  /// Desenfoque más marcado para hojas con mucho texto.
  final bool frosted;

  /// Fuerza el tono del cristal; sin él sigue el de su zona.
  final bool? dark;

  /// Fondo mínimo bajo el contenido para que se lea sobre fotos o videos.
  final Color? fill;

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
    final scoped = TxDark.isScoped(context);
    final dark = this.dark ?? (scoped || Tx.isDark);
    final contrast = Appearance.instance.highContrast;
    final content = padding == null ? child : Padding(padding: padding!, child: child);
    final press = contrast ? null : LiquidPressScope.of(context);
    final shift = contrast ? 0.0 : (clarity == null ? Appearance.instance.glassShift : Appearance.shiftOf(clarity!));
    final surface = CustomPaint(
      painter: _GlassLensPainter(radius: borderRadius, dark: dark, contrast: contrast, press: press, fill: fill, shift: shift),
      foregroundPainter: rim ? _GlassRimPainter(radius: borderRadius, dark: dark, rimTop: rimTop, press: press) : null,
      child: LiquidGlassScope(child: content),
    );
    if (!backdrop) return surface;
    // Un cristal dentro de otro no debe reutilizar la captura de la barra.
    final nested = LiquidGlassScope.nested(context);
    if (frosted) {
      final blur = shift < 0 ? 16 - shift * 10 : 16 * (1 - .5 * shift);
      return ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: surface),
      );
    }
    final filter = liquidGlassFilter(sigma: sigma, shift: shift);
    return ClipRRect(
      borderRadius: borderRadius,
      child: nested
          ? BackdropFilter(filter: filter, child: surface)
          : refraction && !contrast && shift > -.35
              ? LiquidRefraction(radius: borderRadius, fallback: filter, child: surface)
              : BackdropFilter.grouped(filter: filter, child: surface),
    );
  }
}

class _GlassLensPainter extends CustomPainter {
  _GlassLensPainter({required this.radius, required this.dark, required this.contrast, this.press, this.fill, this.shift = 0}) : super(repaint: press);

  final double shift;

  final BorderRadius radius;
  final bool dark;
  final bool contrast;
  final Animation<double>? press;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shape = radius.toRRect(rect);
    canvas.save();
    canvas.clipRRect(shape);

    if (contrast) {
      final solid = dark == Tx.isDark ? Tx.surface1 : (dark ? TxDark.surface1 : Colors.white);
      canvas.drawRect(rect, Paint()..color = Tx.alpha(solid, .92));
      canvas.restore();
      return;
    }
    final base = fill;
    if (base != null) {
      // El tinte nunca baja de la mitad para conservar la lectura.
      final alpha = shift > 0 ? base.a * (1 - .45 * shift) : base.a;
      canvas.drawRect(rect, Paint()..color = base.withValues(alpha: alpha));
    }
    if (shift < 0) {
      final frost = dark ? (Tx.isDark ? Tx.surface2 : TxDark.surface2) : (Tx.isDark ? Colors.white : Tx.surface1);
      canvas.drawRect(rect, Paint()..color = Tx.alpha(frost, -shift * (dark ? .62 : .68)));
    }

    // La luz se concentra en los bordes; el centro queda casi transparente.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .16, .5, .86, 1],
          colors: [
            Tx.alpha(Colors.white, dark ? .045 : .07),
            Tx.alpha(Colors.white, dark ? .005 : 0),
            Tx.alpha(Colors.white, 0),
            Tx.alpha(Colors.white, dark ? .005 : 0),
            Tx.alpha(Colors.white, dark ? .03 : .05),
          ],
        ).createShader(rect),
    );

    // Grosor interior de la lente, difuminado hacia dentro.
    final glow = (press?.value ?? 0).clamp(0.0, 1.0);
    final thickness = math.min(4.5 + 1.5 * glow, size.shortestSide * .12);
    canvas.drawRRect(
      shape.inflate(thickness * .4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, thickness * .45)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .3, .7, 1],
          colors: [
            Tx.alpha(Colors.white, (dark ? .22 : .40) + .12 * glow),
            Tx.alpha(Colors.white, dark ? .01 : .02),
            Tx.alpha(Colors.white, dark ? .01 : .02),
            Tx.alpha(Colors.white, (dark ? .15 : .30) + .1 * glow),
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassLensPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.dark != dark ||
      oldDelegate.contrast != contrast ||
      oldDelegate.press != press ||
      oldDelegate.fill != fill ||
      oldDelegate.shift != shift;
}

class _GlassRimPainter extends CustomPainter {
  _GlassRimPainter({required this.radius, required this.dark, required this.rimTop, this.press}) : super(repaint: press);

  final BorderRadius radius;
  final bool dark;
  final bool rimTop;
  final Animation<double>? press;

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
          ..color = Tx.alpha(Tx.isDark ? Colors.black : Tx.text, .13),
      );
    }
    final glow = (press?.value ?? 0).clamp(0.0, 1.0);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 + .5 * glow
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        transform: GradientRotation(glow * .9),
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
      oldDelegate.radius != radius || oldDelegate.dark != dark || oldDelegate.rimTop != rimTop || oldDelegate.press != press;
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
    this.dark,
    this.fill,
  });

  final bool? dark;
  final Color? fill;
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
      dark: dark,
      fill: fill,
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

  static const _downSpring = SpringDescription(mass: 1, stiffness: 380, damping: 24);
  static const _upSpring = SpringDescription(mass: 1, stiffness: 210, damping: 14);
  int _tapId = 0;

  void _to(AnimationController c, double target, SpringDescription spring) {
    c.animateWith(SpringSimulation(spring, c.value, target, c.velocity,
        tolerance: const Tolerance(distance: .001, velocity: .01)));
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || !widget.enabled) return;
    _tapId++;
    _pointer = e.pointer;
    _start = e.position;
    _touch = e.localPosition;
    _to(_press, 1, _downSpring);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.position - _start;
    if (d.distance > 48) {
      _release();
      return;
    }
    _touch = e.localPosition;
    _x.value = d.dx * .24;
    _y.value = d.dy * .24;
  }

  void _release({bool tap = false}) {
    if (_pointer == null) return;
    _pointer = null;
    // Un toque rápido termina de hundirse con suavidad y luego rebota.
    if (tap && Appearance.instance.liquidGlass && _press.value < .6) {
      final id = ++_tapId;
      _press.animateTo(.6, duration: Duration(milliseconds: (40 + 60 * (1 - _press.value / .6)).round()), curve: Curves.easeOutCubic).then((_) {
        if (mounted && id == _tapId && _pointer == null) _to(_press, 0, _upSpring);
      }, onError: (_) {});
    } else {
      _to(_press, 0, _upSpring);
    }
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
        if (e.pointer == _pointer) _release(tap: (e.position - _start).distance < 12);
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _release();
      },
      child: AnimatedBuilder(
        animation: _motion,
        child: glass ? LiquidPressScope(press: _press, child: widget.child) : widget.child,
        builder: (context, child) {
          final p = _press.value;
          final compress = widget.compress || !glass;
          final sx = compress ? 1 - (glass ? .05 : .035) * p : 1 + .14 * p;
          final sy = compress ? 1 - (glass ? .065 : .045) * p : 1 + .11 * p;
          final stretch = glass ? (_x.value.abs() / 120).clamp(0.0, .07) : 0.0;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translateByDouble(glass ? _x.value : 0, glass ? _y.value : 0, 0, 1)
              ..scaleByDouble(sx + stretch, sy - stretch * .5, 1, 1),
            child: CustomPaint(
              foregroundPainter: glass && !Appearance.instance.highContrast
                  ? _TouchLightPainter(position: _touch, intensity: p.clamp(0.0, 1.0), dark: Tx.isDark || TxDark.isScoped(context))
                  : null,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Aparición elástica de una gota de cristal. Solo escala, para no romper el filtro del fondo.
class LiquidGlassAppear extends StatefulWidget {
  const LiquidGlassAppear({super.key, required this.child, this.delay = 0});

  final Widget child;
  final int delay;

  @override
  State<LiquidGlassAppear> createState() => _LiquidGlassAppearState();
}

class _LiquidGlassAppearState extends State<LiquidGlassAppear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: 560 + widget.delay));
  late final Animation<double> _scale = Tween(begin: .82, end: 1.0).animate(
    CurvedAnimation(parent: _c, curve: Interval(widget.delay / (560 + widget.delay), 1, curve: const LiquidSpringCurve())),
  );

  @override
  void initState() {
    super.initState();
    if (Appearance.instance.liquidGlass && !Appearance.instance.reduceMotion) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!Appearance.instance.liquidGlass || Appearance.motionReduced(context)) return widget.child;
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}

/// Resorte amortiguado expresado como curva.
class LiquidSpringCurve extends Curve {
  const LiquidSpringCurve();

  static final _sim = SpringSimulation(const SpringDescription(mass: 1, stiffness: 180, damping: 17), 0, 1, 0);

  @override
  double transformInternal(double t) => t >= 1 ? 1 : _sim.x(t * .6);
}

/// Selección de pestañas que se desplaza como una gota: el borde delantero avanza antes que el trasero.
class LiquidDroplet extends StatefulWidget {
  const LiquidDroplet({super.key, required this.rect, required this.child});

  final Rect rect;
  final Widget child;

  @override
  State<LiquidDroplet> createState() => _LiquidDropletState();
}

class _LiquidDropletState extends State<LiquidDroplet> with TickerProviderStateMixin {
  late final _l = AnimationController.unbounded(vsync: this, value: widget.rect.left);
  late final _r = AnimationController.unbounded(vsync: this, value: widget.rect.right);
  late final _t = AnimationController.unbounded(vsync: this, value: widget.rect.top);
  late final _b = AnimationController.unbounded(vsync: this, value: widget.rect.bottom);
  late final _all = Listenable.merge([_l, _r, _t, _b]);

  static const _lead = SpringDescription(mass: 1, stiffness: 420, damping: 30);
  static const _trail = SpringDescription(mass: 1, stiffness: 190, damping: 19);

  @override
  void didUpdateWidget(covariant LiquidDroplet old) {
    super.didUpdateWidget(old);
    final a = old.rect, b = widget.rect;
    if (a == b) return;
    if (Appearance.instance.reduceMotion || (a.top != b.top && a.left == b.left)) {
      _l.value = b.left;
      _r.value = b.right;
      _t.value = b.top;
      _b.value = b.bottom;
      return;
    }
    final rightward = b.left > a.left;
    void go(AnimationController c, double v, SpringDescription s) =>
        c.animateWith(SpringSimulation(s, c.value, v, c.velocity, tolerance: const Tolerance(distance: .05, velocity: .5)));
    go(_l, b.left, rightward ? _trail : _lead);
    go(_r, b.right, rightward ? _lead : _trail);
    go(_t, b.top, _lead);
    go(_b, b.bottom, _lead);
  }

  @override
  void dispose() {
    _l.dispose();
    _r.dispose();
    _t.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _all,
        child: widget.child,
        builder: (_, child) {
          final width = math.max(1.0, _r.value - _l.value);
          final h = math.max(1.0, _b.value - _t.value);
          // Al estirarse, la gota se adelgaza un poco.
          final squeeze = ((width - widget.rect.width).abs() / math.max(1, widget.rect.width)).clamp(0.0, 1.0) * h * .14;
          return Positioned(
            left: _l.value,
            top: _t.value + squeeze / 2,
            width: width,
            height: math.max(1, h - squeeze),
            child: child!,
          );
        },
      );
}

/// Reflejo suave bajo el dedo; desaparece al soltar.
class _TouchLightPainter extends CustomPainter {
  const _TouchLightPainter({required this.position, required this.intensity, required this.dark});

  final Offset position;
  final double intensity;
  final bool dark;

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
            Tx.alpha(Colors.white, (dark ? .16 : .22) * intensity),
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
