import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Logo de TREVIX: cuadro redondeado con el degradado de la marca y el «#» blanco (mismo trazo que la web).
class TrevixLogo extends StatelessWidget {
  const TrevixLogo({super.key, this.size = 36, this.glow = false, this.progress = 1});

  final double size;
  final bool glow;

  /// Cuánto del «#» está dibujado (0–1).
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: glow
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(size * 18 / 64),
              boxShadow: [
                BoxShadow(color: Tx.alpha(Tx.purple, .55), blurRadius: size * .6, spreadRadius: size * .02),
                BoxShadow(color: Tx.alpha(Tx.blue, .35), blurRadius: size * 1.1, offset: Offset(size * .1, size * .2)),
              ],
            )
          : null,
      child: CustomPaint(painter: _LogoPainter(progress: progress)),
    );
  }
}

/// Logo que se dibuja solo (trazo del «#»): ideal como loader de arranque.
class TrevixLogoDraw extends StatefulWidget {
  const TrevixLogoDraw({super.key, this.size = 92, this.glow = true, this.loop = true});

  final double size;
  final bool glow;
  final bool loop;

  @override
  State<TrevixLogoDraw> createState() => _TrevixLogoDrawState();
}

class _TrevixLogoDrawState extends State<TrevixLogoDraw> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.loop) {
      _c.repeat();
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        // 0–0.72 dibuja; 0.72–1 respira / reinicia suave.
        final t = _c.value;
        final draw = t < .72 ? Curves.easeInOutCubic.transform(t / .72) : 1.0;
        final pulse = t < .72 ? 1.0 : 1.0 + .04 * math.sin((t - .72) / .28 * math.pi);
        return Transform.scale(
          scale: pulse,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: widget.glow
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.size * 18 / 64),
                    boxShadow: [
                      BoxShadow(color: Tx.alpha(Tx.purple, .55), blurRadius: widget.size * .6, spreadRadius: widget.size * .02),
                      BoxShadow(color: Tx.alpha(Tx.blue, .35), blurRadius: widget.size * 1.1, offset: Offset(widget.size * .1, widget.size * .2)),
                    ],
                  )
                : null,
            child: CustomPaint(painter: _LogoPainter(progress: draw)),
          ),
        );
      },
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(18 * s));
    canvas.drawRRect(rrect, Paint()..shader = Tx.brand.createShader(rect));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.6, -.7),
          radius: .9,
          colors: [Colors.white.withAlpha(46), Colors.white.withAlpha(0)],
        ).createShader(rect),
    );

    final pen = Paint()
      ..color = Colors.white
      ..strokeWidth = 5.5 * s
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(27.5 * s, 14.5 * s)
      ..lineTo(23 * s, 49.5 * s)
      ..moveTo(41 * s, 14.5 * s)
      ..lineTo(36.5 * s, 49.5 * s)
      ..moveTo(16.5 * s, 26 * s)
      ..lineTo(48.5 * s, 26 * s)
      ..moveTo(15.5 * s, 38 * s)
      ..lineTo(47.5 * s, 38 * s);

    for (final metric in path.computeMetrics()) {
      final extract = metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0));
      canvas.drawPath(extract, pen);
    }
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) => oldDelegate.progress != progress;
}

/// Texto con el degradado de la marca.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style, Gradient? gradient, this.align}) : _gradient = gradient;

  final String text;
  final TextStyle style;
  final Gradient? _gradient;
  Gradient get gradient => _gradient ?? Tx.brandText;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => gradient.createShader(Offset.zero & bounds.size),
      child: Text(text, style: style, textAlign: align),
    );
  }
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 30, this.gradientText = false});

  final double size;
  final bool gradientText;

  @override
  Widget build(BuildContext context) {
    final style = Tx.display(size * .68, weight: FontWeight.w700).copyWith(letterSpacing: 1.6);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      TrevixLogo(size: size),
      SizedBox(width: size * .32),
      if (gradientText)
        GradientText('TREVIX', style: style, gradient: LinearGradient(colors: Tx.isDark ? const [Colors.white, Tx.purple300, Tx.blue400] : [Tx.text, Tx.purple, Tx.blue]))
      else
        Text('TREVIX', style: style),
    ]);
  }
}

/// Logotipo de OOODAAA, empresa creadora de TREVIX: blanco en modo oscuro, azul y colores en modo claro.
class OoodaaaLogo extends StatelessWidget {
  const OoodaaaLogo({super.key, this.height = 32, this.dark});

  final double height;

  /// Fuerza la versión (p. ej. en pantallas siempre negras); null = según el tema.
  final bool? dark;

  static const aspectRatio = 1024 / 352;

  @override
  Widget build(BuildContext context) {
    final isDark = dark ?? Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'OOODAAA',
      image: true,
      child: Image.asset(
        isDark ? 'assets/icon/ooodaaa_white.png' : 'assets/icon/ooodaaa_color.png',
        height: height,
        width: height * aspectRatio,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// Comprueba si un nombre de usuario corresponde a la cuenta oficial de IX (@soport).
bool isIxAccount(String? username, {String supportUsername = 'soport'}) {
  if (username == null || username.isEmpty) return false;
  return username.trim().toLowerCase() == supportUsername.trim().toLowerCase();
}

/// Logo oficial de IX (asistente de inteligencia artificial de TREVIX).
/// Monograma geométrico «IX» con chispa IA sobre el degradado de marca TREVIX.
class IxLogo extends StatelessWidget {
  const IxLogo({
    super.key,
    this.size = 36,
    this.glow = false,
    this.circular = false,
    this.ring = false,
  });

  final double size;
  final bool glow;
  final bool circular;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final radius = circular ? BorderRadius.circular(size / 2) : BorderRadius.circular(size * 18 / 64);
    Widget mark = Container(
      width: size,
      height: size,
      decoration: glow
          ? BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(color: Tx.alpha(Tx.brandColors.core, .52), blurRadius: size * .55, spreadRadius: size * .01),
                BoxShadow(color: Tx.alpha(Tx.brandColors.tertiary, .32), blurRadius: size * .85, offset: Offset(size * .08, size * .16)),
              ],
            )
          : null,
      child: CustomPaint(
        painter: _IxLogoPainter(
          mid: Tx.brandColors.mid,
          core: Tx.brandColors.core,
          secondary: Tx.brandColors.secondary,
          tertiary: Tx.brandColors.tertiary,
          circular: circular,
        ),
      ),
    );
    if (ring) {
      final gap = size > 56 ? 3.0 : 2.0;
      mark = Container(
        padding: EdgeInsets.all(gap),
        decoration: BoxDecoration(
          shape: circular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circular ? null : BorderRadius.circular((size + gap * 2) * 18 / 64),
          gradient: Tx.ring,
        ),
        child: Container(
          padding: EdgeInsets.all(gap * .75),
          decoration: BoxDecoration(
            shape: circular ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circular ? null : BorderRadius.circular(size * 18 / 64),
            color: Tx.bg,
          ),
          child: mark,
        ),
      );
    }
    return mark;
  }
}

class _IxLogoPainter extends CustomPainter {
  const _IxLogoPainter({
    required this.mid,
    required this.core,
    required this.secondary,
    required this.tertiary,
    required this.circular,
  });

  final Color mid;
  final Color core;
  final Color secondary;
  final Color tertiary;
  final bool circular;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64;
    final rect = Offset.zero & size;
    final rrect = circular
        ? RRect.fromRectAndRadius(rect, Radius.circular(size.width / 2))
        : RRect.fromRectAndRadius(rect, Radius.circular(18 * s));

    // Fondo con degradado de marca enriquecido hacia cian IA en la esquina inferior derecha.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [mid, core, secondary, tertiary],
          stops: const [0.0, 0.38, 0.78, 1.0],
        ).createShader(rect),
    );

    // Brillo especular superior izquierdo (mismo ADN de vidrio que TrevixLogo).
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.62, -.68),
          radius: .92,
          colors: [Colors.white.withAlpha(64), Colors.white.withAlpha(0)],
        ).createShader(rect),
    );

    // Halo sutil inferior derecho para profundidad.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.72, .75),
          radius: .75,
          colors: [tertiary.withAlpha(90), Colors.transparent],
        ).createShader(rect),
    );

    // Filo interior luminoso.
    canvas.drawRRect(
      rrect.deflate(0.9 * s),
      Paint()
        ..color = Colors.white.withAlpha(48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * s,
    );

    final stroke = Paint()
      ..color = Colors.white
      ..strokeWidth = 5.4 * s
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Letra «I»: trazo vertical limpio.
    canvas.drawLine(Offset(19.5 * s, 26.5 * s), Offset(19.5 * s, 46.0 * s), stroke);

    // Chispa IA de 4 puntas coronando la «I».
    final spark = Path()
      ..moveTo(19.5 * s, 11.8 * s)
      ..quadraticBezierTo(20.1 * s, 16.4 * s, 24.7 * s, 17.0 * s)
      ..quadraticBezierTo(20.1 * s, 17.6 * s, 19.5 * s, 22.2 * s)
      ..quadraticBezierTo(18.9 * s, 17.6 * s, 14.3 * s, 17.0 * s)
      ..quadraticBezierTo(18.9 * s, 16.4 * s, 19.5 * s, 11.8 * s)
      ..close();
    canvas.drawPath(spark, Paint()..color = Colors.white);

    // Letra «X»: dos diagonales cruzadas con equilibrio óptico.
    canvas.drawLine(Offset(29.8 * s, 22.0 * s), Offset(46.8 * s, 46.0 * s), stroke);
    canvas.drawLine(Offset(46.8 * s, 22.0 * s), Offset(29.8 * s, 46.0 * s), stroke);

    // Micro-destello secundario arriba a la derecha.
    canvas.drawCircle(Offset(48.8 * s, 15.8 * s), 2.1 * s, Paint()..color = Colors.white.withAlpha(215));
  }

  @override
  bool shouldRepaint(covariant _IxLogoPainter old) =>
      old.mid != mid || old.core != core || old.secondary != secondary || old.tertiary != tertiary || old.circular != circular;
}

/// Etiqueta compacta «IA» para distinguir a IX en cabeceras y bandeja de chats.
class IxBadge extends StatelessWidget {
  const IxBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 6.5, vertical: compact ? 1.5 : 2),
      decoration: BoxDecoration(
        gradient: Tx.brandSoft,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Tx.alpha(Tx.accent, .42), width: 1),
      ),
      child: Text(
        'IA',
        style: Tx.display(compact ? 9.5 : 10, weight: FontWeight.w800, color: Tx.accent, height: 1.05).copyWith(letterSpacing: .5),
      ),
    );
  }
}
