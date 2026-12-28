import 'package:flutter/material.dart';

import '../core/appearance.dart';
import '../core/theme.dart';
import 'liquid_glass.dart';

/// Fondo suave de marca para que el cristal de la bandeja de chats se distinga.
class ChatGlassBackground extends StatelessWidget {
  const ChatGlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!Appearance.instance.liquidGlass) return child;
    final dark = Tx.isDark;
    final b = Tx.brandColors;
    Widget glow(Alignment center, Color color, double radius) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: center,
              radius: radius,
              colors: [color, Tx.alpha(color, 0)],
            ),
          ),
        );
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: Tx.bg),
      IgnorePointer(child: glow(const Alignment(-1, -.9), Tx.alpha(b.core, dark ? .30 : .18), 1.1)),
      IgnorePointer(child: glow(const Alignment(1, -.1), Tx.alpha(b.secondary, dark ? .22 : .13), 1.0)),
      IgnorePointer(child: glow(const Alignment(-.6, 1), Tx.alpha(b.tertiary, dark ? .16 : .14), 1.0)),
      child,
    ]);
  }
}

/// Cristal líquido de los chats, con un tinte ligero para conservar la lectura.
class ChatGlass extends StatelessWidget {
  const ChatGlass({
    super.key,
    required this.child,
    this.radius = 20,
    this.borderRadius,
    this.padding,
    this.refraction = false,
    this.backdrop = true,
    this.tint,
    this.original,
  });

  /// Diseño original cuando el vidrio líquido está desactivado en Apariencia.
  final Widget Function(Widget child)? original;

  final Widget child;
  final double radius;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool refraction;
  final bool backdrop;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    if (!Appearance.instance.liquidGlass) {
      if (original != null) return original!(child);
      return padding == null ? child : Padding(padding: padding!, child: child);
    }
    final shape = borderRadius ?? BorderRadius.circular(radius);
    final contrast = Appearance.instance.highContrast;
    final base = tint ?? Tx.alpha(Tx.isDark ? Tx.surface1 : Colors.white, Tx.isDark ? .16 : .22);
    final fill = base.withValues(alpha: base.a * .75);
    return LiquidGlassPane(
      borderRadius: shape,
      sigma: 8,
      refraction: refraction,
      backdrop: backdrop,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: contrast ? Colors.transparent : fill,
          borderRadius: shape,
        ),
        child: padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );
  }
}
