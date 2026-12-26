import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/appearance.dart';
import '../core/theme.dart';

/// Superficie de liquid glass: desenfoque fuerte, relleno translúcido y filo especular.
/// Con el estilo apagado deja el hijo tal cual, sin costo de desenfoque.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.sigma = 28,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double sigma;

  static bool get enabled => Appearance.instance.liquidGlass;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final radius = borderRadius ?? BorderRadius.zero;
    final dark = Tx.isDark;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Tx.alpha(Colors.white, dark ? .16 : .55),
                Tx.alpha(Tx.surface2, dark ? .42 : .62),
                Tx.alpha(Tx.bg, dark ? .55 : .72),
              ],
            ),
            border: Border.all(color: Tx.alpha(Colors.white, dark ? .28 : .7), width: 0.8),
            boxShadow: [
              BoxShadow(color: Tx.alpha(Colors.black, dark ? .28 : .08), blurRadius: 24, offset: const Offset(0, 8)),
            ],
          ),
          child: padding == null ? child : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}

/// Franja de barra (compositor, comentarios, selección). Con liquid glass deja ver lo de detrás.
class GlassStrip extends StatelessWidget {
  const GlassStrip({super.key, required this.child, this.topBorder = true});

  final Widget child;
  final bool topBorder;

  @override
  Widget build(BuildContext context) {
    final liquid = Appearance.instance.liquidGlass;
    final strip = DecoratedBox(
      decoration: BoxDecoration(
        color: liquid ? Tx.alpha(Tx.surface1, Tx.isDark ? .46 : .62) : Tx.surface1,
        border: topBorder
            ? Border(top: BorderSide(color: liquid ? Tx.alpha(Colors.white, Tx.isDark ? .22 : .55) : Tx.border))
            : null,
      ),
      child: child,
    );
    if (!liquid) return strip;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: strip,
      ),
    );
  }
}
