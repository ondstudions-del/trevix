import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'universe_particles.dart';

/// Fondo cinematográfico: auroras, estrellas en profundidad y destellos de lente.
class UniverseBackdrop extends StatelessWidget {
  const UniverseBackdrop({super.key, required this.figures, required this.progress, required this.time, required this.beat, required this.still});

  final List<UniverseFigure> figures;
  final ValueListenable<double> progress;
  final ValueListenable<double> time;
  final ValueListenable<double> beat;
  final bool still;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _BackdropPainter(figures, progress, time, beat, still)),
      );
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.figures, this.progress, this.time, this.beat, this.still) : super(repaint: Listenable.merge([progress, time]));

  final List<UniverseFigure> figures;
  final ValueListenable<double> progress;
  final ValueListenable<double> time;
  final ValueListenable<double> beat;
  final bool still;

  static const _stars = 150;
  static final Float32List _seed = () {
    final r = math.Random(42);
    return Float32List.fromList([for (var i = 0; i < _stars * 3; i++) r.nextDouble()]);
  }();
  static final _layers = List.generate(3, (_) => Float32List(_stars * 2));
  static final _paint = Paint()..strokeCap = StrokeCap.round;

  void _orb(Canvas canvas, Offset c, double r, Color color, double a) {
    canvas.drawCircle(
      c,
      r,
      Paint()..shader = RadialGradient(colors: [Tx.alpha(color, a), Tx.alpha(color, a * .35), Tx.alpha(color, 0)], stops: const [0, .45, 1])
          .createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value.clamp(0.0, figures.length - 1.0);
    final tone = UniverseTone.at(figures, still ? p.roundToDouble() : p);
    final t = still ? 2.0 : time.value;
    final pulse = still ? 0.0 : beat.value;
    final w = size.width, h = size.height, s = size.shortestSide;

    _orb(canvas, Offset(w * (.15 + .12 * math.sin(t * .21)), h * (.18 + .06 * math.cos(t * .17))), s * .95, tone.deep[0], .42 + .06 * pulse);
    _orb(canvas, Offset(w * (.92 + .1 * math.cos(t * .19)), h * (.46 + .08 * math.sin(t * .23))), s * .85, tone.deep[1], .34 + .05 * pulse);
    _orb(canvas, Offset(w * (.3 + .15 * math.sin(t * .13 + 2)), h * (.92 + .04 * math.cos(t * .2))), s * .9, tone.stops[3], .16);

    // Cinta de aurora que ondula detrás de la figura.
    for (var k = 0; k < 2; k++) {
      final path = Path();
      final base = h * (.26 + k * .14);
      for (var i = 0; i <= 24; i++) {
        final x = w * i / 24;
        final y = base + math.sin(i / 24 * 4 + t * (.35 + k * .15) + k * 2) * 34;
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      final c = tone.stops[k == 0 ? 2 : 3];
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 46
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 34)
          ..shader = LinearGradient(colors: [Tx.alpha(c, 0), Tx.alpha(c, .22), Tx.alpha(c, 0)]).createShader(Offset.zero & size),
      );
    }

    // Estrellas en tres capas: las cercanas se mueven más al cambiar de escena.
    final counts = [0, 0, 0];
    for (var i = 0; i < _stars; i++) {
      final l = i % 3;
      final depth = (l + 1) / 3;
      final x = (_seed[i * 3] - p * .05 * depth - t * .004 * depth) % 1;
      final y = (_seed[i * 3 + 1] - t * .006 * depth) % 1;
      final k = counts[l]++ * 2;
      _layers[l][k] = x * w;
      _layers[l][k + 1] = y * h;
    }
    for (var l = 0; l < 3; l++) {
      final twinkle = .75 + .25 * math.sin(t * (1.1 + l * .4) + l);
      _paint
        ..color = Tx.alpha(Color.lerp(Colors.white, tone.stops[0], .4)!, (.16 + l * .14) * twinkle)
        ..strokeWidth = .9 + l * .7;
      canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_layers[l], 0, counts[l] * 2), _paint);
    }

    // Destello de lente que se enciende al cambiar de escena.
    final between = still ? 0.0 : math.sin((p - p.floor()) * math.pi);
    final idle = still ? 0.0 : math.max(0.0, math.sin(t * .45)) * .35;
    final flare = math.max(between, idle);
    if (flare > .02) {
      final c = Offset(w * (.25 + .5 * (between > idle ? p - p.floor() : .5 + .5 * math.sin(t * .1))), h * .3);
      final streak = Rect.fromCenter(center: c, width: w * 1.1, height: 2.2);
      canvas.drawRect(
        streak,
        Paint()..shader = LinearGradient(colors: [Tx.alpha(tone.stops[3], 0), Tx.alpha(Colors.white, .55 * flare), Tx.alpha(tone.stops[3], 0)]).createShader(streak),
      );
      _orb(canvas, c, 60, tone.stops[0], .35 * flare);
      for (var i = 1; i <= 3; i++) {
        final g = Offset.lerp(c, Offset(w - c.dx, h * .8), i * .22)!;
        canvas.drawCircle(g, 8.0 + i * 7, Paint()..color = Tx.alpha(tone.stops[i % 4], .07 * flare));
      }
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.figures != figures || old.still != still;
}

/// Viñeta suave sobre los bordes.
class UniverseVignette extends StatelessWidget {
  const UniverseVignette({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 1.05,
              colors: [Tx.alpha(Colors.black, 0), Tx.alpha(Colors.black, 0), Tx.alpha(Colors.black, .55)],
              stops: const [0, .55, 1],
            ),
          ),
        ),
      );
}
