import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/appearance.dart';
import '../core/theme.dart';

/// Vidrio TREVIX: el fondo se ve a través, con desenfoque y el color vivo de detrás.
ImageFilter liquidGlassFilter({double sigma = 36}) {
  return ImageFilter.compose(
    outer: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
    inner: const ColorFilter.matrix(<double>[
      1.28, -0.12, -0.12, 0, 0,
      -0.1, 1.26, -0.1, 0, 0,
      -0.1, -0.1, 1.32, 0, 0,
      0, 0, 0, 1, 0,
    ]),
  );
}

/// Cristal líquido propio: casi sin tinte, filo fino y un borde con el degradado de la marca.
class LiquidGlassPane extends StatelessWidget {
  const LiquidGlassPane({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.sigma = 36,
    this.padding,
    this.rimTop = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double sigma;
  final EdgeInsetsGeometry? padding;
  /// El menú superior lo apaga para que no quede una raya bajo la barra de estado.
  final bool rimTop;

  @override
  Widget build(BuildContext context) {
    final dark = Tx.isDark;
    final content = padding == null ? child : Padding(padding: padding!, child: child);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: liquidGlassFilter(sigma: sigma),
        child: CustomPaint(
          foregroundPainter: _GlassRimPainter(radius: borderRadius, dark: dark, rimTop: rimTop),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              color: Tx.alpha(Colors.white, dark ? .035 : .10),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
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
    final rrect = radius.toRRect(rect).deflate(0.55);
    if (!rimTop) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 1.4, size.width, size.height));
    }
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Tx.alpha(Colors.white, dark ? .62 : .88),
          Tx.alpha(Tx.purple500, dark ? .34 : .28),
          Tx.alpha(Tx.cyan, dark ? .22 : .2),
          Tx.alpha(Colors.white, dark ? .16 : .34),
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
    this.sigma = 32,
    this.rim = true,
    this.rimTop = true,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double sigma;
  final bool rim;
  final bool rimTop;

  static bool get enabled => Appearance.instance.liquidGlass;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LiquidGlassPane(
      borderRadius: borderRadius ?? BorderRadius.zero,
      sigma: sigma,
      padding: padding,
      rimTop: rimTop,
      child: child,
    );
  }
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
    return LiquidGlassPane(sigma: 36, child: child);
  }
}
