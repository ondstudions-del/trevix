import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/brand_theme.dart';
import '../../core/theme.dart';

enum UniverseShape { dust, planet, globe, glass, feed, palette, channels, live, blur, clock, spark, play, chat, shield, waves, rings, hash }

/// Cómo viajan las partículas al llegar a una figura.
enum UniverseMove { swirl, burst, sweep, wave }

/// Tonos de una escena, de claro a intenso.
class UniverseTone {
  const UniverseTone(this.stops, this.deep);

  factory UniverseTone.of(BrandColors b) => UniverseTone([b.soft, b.mid, b.secondarySoft, b.tertiary], [b.core, b.secondary]);

  static const live = UniverseTone([Tx.liveRed, Tx.liveOrange, Tx.liveRed, Tx.liveOrange], [Tx.liveRed, Tx.liveOrange]);
  static const dim = UniverseTone([TxDark.muted, TxDark.subtle, TxDark.surface4, TxDark.subtle], [TxDark.surface4, TxDark.surface3]);

  final List<Color> stops;
  final List<Color> deep;

  LinearGradient get gradient => LinearGradient(colors: stops);

  static UniverseTone lerp(UniverseTone a, UniverseTone b, double t) {
    if (t <= 0 || identical(a, b)) return a;
    if (t >= 1) return b;
    return UniverseTone(
      [for (var i = 0; i < 4; i++) Color.lerp(a.stops[i], b.stops[i], t)!],
      [for (var i = 0; i < 2; i++) Color.lerp(a.deep[i], b.deep[i], t)!],
    );
  }

  static UniverseTone at(List<UniverseFigure> figures, double progress) {
    final p = progress.clamp(0.0, figures.length - 1.0);
    final i = p.floor();
    return lerp(figures[i].tone, figures[math.min(i + 1, figures.length - 1)].tone, p - i);
  }
}

/// Dónde y cómo se dibuja una figura. [center] va de 0 a 1 en la pantalla y [scale] es relativo al lado corto.
class UniverseFigure {
  const UniverseFigure(this.shape, {required this.tone, this.center = const Offset(.5, .3), this.scale = .34, this.opacity = 1, this.move = UniverseMove.swirl});

  final UniverseShape shape;
  final UniverseTone tone;
  final Offset center;
  final double scale;
  final double opacity;
  final UniverseMove move;
}

/// Pulso suave al ritmo de la música de la bienvenida (0 a 1).
double universePulse(double seconds) {
  final phase = (seconds * 68 / 60) % 1;
  return math.pow(1 - phase, 3).toDouble();
}

/// Campo de partículas holográficas que se transforma entre figuras siguiendo [progress] (índice con decimales).
class UniverseParticles extends StatelessWidget {
  const UniverseParticles({super.key, required this.figures, required this.progress, required this.time, required this.beat, required this.still});

  final List<UniverseFigure> figures;
  final ValueListenable<double> progress;
  final ValueListenable<double> time;
  final ValueListenable<double> beat;
  final bool still;

  /// Prepara una figura antes de mostrarla para que el cambio de escena no se trabe.
  static void warm(UniverseShape shape) => _cloud(shape);

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _ParticlePainter(figures, progress, time, beat, still)),
      );
}

const int _n = 760;

class _Cloud {
  _Cloud(this.pts, this.spin);

  final Float32List pts;
  final bool spin;
}

final Map<UniverseShape, _Cloud> _clouds = {};

_Cloud _cloud(UniverseShape s) => _clouds.putIfAbsent(s, () => _build(s));

List<List<double>> _sphere(int n, double r) => [
      for (var i = 0; i < n; i++)
        () {
          final y = 1 - i / (n - 1) * 2;
          final rad = math.sqrt(1 - y * y);
          final a = i * 2.39996;
          return [math.cos(a) * rad * r, y * r, math.sin(a) * rad * r];
        }(),
    ];

_Cloud _build(UniverseShape s) {
  List<List<double>> pts;
  var spin = false;
  switch (s) {
    case UniverseShape.planet:
      spin = true;
      pts = _sphere((_n * .62).round(), .52);
      final ring = _n - pts.length;
      for (var i = 0; i < ring; i++) {
        final r = .76 + (i % 3) * .13;
        final a = i / ring * math.pi * 2;
        pts.add([math.cos(a) * r, 0, math.sin(a) * r]);
      }
    case UniverseShape.globe:
      spin = true;
      pts = _sphere(_n, .8);
    case UniverseShape.dust:
      final rnd = math.Random(11);
      pts = [for (var i = 0; i < _n; i++) [rnd.nextDouble() * 2 - 1, rnd.nextDouble() * 2 - 1, rnd.nextDouble()]];
    default:
      pts = _sample(_path(s));
  }
  pts.sort((a, b) => math.atan2(a[1], a[0]).compareTo(math.atan2(b[1], b[0])));
  final out = Float32List(_n * 3);
  for (var i = 0; i < _n; i++) {
    final p = pts[(i * pts.length / _n).floor()];
    out[i * 3] = p[0];
    out[i * 3 + 1] = p[1];
    out[i * 3 + 2] = p[2];
  }
  return _Cloud(out, spin);
}

/// Reparte puntos dentro de una figura dibujada en un lienzo de 200 × 200.
List<List<double>> _sample(Path path) {
  const res = 100;
  final cells = <int>[];
  for (var y = 0; y < res; y++) {
    for (var x = 0; x < res; x++) {
      if (path.contains(Offset(x * 2 + 1, y * 2 + 1))) cells.add(y * res + x);
    }
  }
  if (cells.isEmpty) return [[0, 0, 0]];
  final rnd = math.Random(5);
  final out = <List<double>>[];
  final step = math.max(1.0, math.sqrt(cells.length / _n));
  final set = cells.toSet();
  for (var y = step / 2; y < res; y += step) {
    for (var x = step / 2; x < res; x += step) {
      if (set.contains(y.floor() * res + x.floor())) {
        out.add([x / res * 2 - 1, y / res * 2 - 1, (rnd.nextDouble() - .5) * .12]);
      }
    }
  }
  return out;
}

Path _rr(double x, double y, double w, double h, double r) => Path()..addRRect(RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r)));
Path _c(double x, double y, double r) => Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
Path _u(Path a, Path b) => Path.combine(PathOperation.union, a, b);
Path _d(Path a, Path b) => Path.combine(PathOperation.difference, a, b);
Path _ring(double x, double y, double r, double w) => _d(_c(x, y, r), _c(x, y, r - w));
Path _frame(double x, double y, double w, double h, double r, double t) => _d(_rr(x, y, w, h, r), _rr(x + t, y + t, w - 2 * t, h - 2 * t, math.max(1, r - t)));
Path _all(List<Path> ps) => ps.reduce(_u);
Path _poly(List<double> v) {
  final p = Path()..moveTo(v[0], v[1]);
  for (var i = 2; i < v.length; i += 2) {
    p.lineTo(v[i], v[i + 1]);
  }
  return p..close();
}

Path _bar(double x1, double y1, double x2, double y2, double w) {
  final a = Offset(x1, y1), b = Offset(x2, y2);
  final d = b - a;
  final n = Offset(-d.dy, d.dx) / d.distance * (w / 2);
  return _all([
    _poly([a.dx + n.dx, a.dy + n.dy, b.dx + n.dx, b.dy + n.dy, b.dx - n.dx, b.dy - n.dy, a.dx - n.dx, a.dy - n.dy]),
    _c(x1, y1, w / 2),
    _c(x2, y2, w / 2),
  ]);
}

Path _arc(double x, double y, double r, double w, double from, double sweep) {
  final p = Path()
    ..addArc(Rect.fromCircle(center: Offset(x, y), radius: r), from, sweep)
    ..arcTo(Rect.fromCircle(center: Offset(x, y), radius: r - w), from + sweep, -sweep, false)
    ..close();
  return p;
}

Path _star(double x, double y, double r) => Path()
  ..moveTo(x, y - r)
  ..quadraticBezierTo(x + r * .14, y - r * .14, x + r, y)
  ..quadraticBezierTo(x + r * .14, y + r * .14, x, y + r)
  ..quadraticBezierTo(x - r * .14, y + r * .14, x - r, y)
  ..quadraticBezierTo(x - r * .14, y - r * .14, x, y - r)
  ..close();

Path _wave(double y, double w) {
  final top = <Offset>[], bottom = <Offset>[];
  for (var i = 0; i <= 24; i++) {
    final x = 24 + i / 24 * 152;
    final dy = -math.sin(i / 24 * math.pi * 2) * 16;
    top.add(Offset(x, y + dy - w / 2));
    bottom.add(Offset(x, y + dy + w / 2));
  }
  final p = Path()..addPolygon([...top, ...bottom.reversed], true);
  return _all([p, _c(24, y, w / 2), _c(176, y, w / 2)]);
}

Path _path(UniverseShape s) {
  switch (s) {
    case UniverseShape.glass:
      return _all([
        _frame(18, 26, 120, 100, 26, 11),
        _frame(62, 74, 120, 100, 26, 11),
        _bar(38, 62, 60, 44, 9),
        _bar(84, 150, 120, 150, 9),
      ]);
    case UniverseShape.feed:
      return _all([
        _frame(44, 12, 112, 176, 20, 10),
        _c(70, 42, 9),
        _rr(86, 37, 48, 10, 5),
        _rr(62, 60, 76, 44, 9),
        _c(70, 124, 9),
        _rr(86, 119, 48, 10, 5),
        _rr(62, 142, 76, 26, 8),
      ]);
    case UniverseShape.palette:
      var p = _c(100, 100, 84);
      p = _d(p, _c(146, 146, 30));
      for (final o in const [Offset(62, 92), Offset(82, 56), Offset(122, 54), Offset(148, 88), Offset(86, 134)]) {
        p = _d(p, _c(o.dx, o.dy, 13));
      }
      return p;
    case UniverseShape.channels:
      return _all([
        _poly([36, 78, 70, 78, 150, 34, 150, 166, 70, 122, 36, 122]),
        _rr(52, 116, 24, 50, 8),
        _arc(150, 100, 34, 10, -.9, 1.8),
      ]);
    case UniverseShape.live:
      return _all([
        _c(100, 100, 20),
        _arc(100, 100, 52, 12, -.8, 1.6),
        _arc(100, 100, 52, 12, math.pi - .8, 1.6),
        _arc(100, 100, 86, 12, -.85, 1.7),
        _arc(100, 100, 86, 12, math.pi - .85, 1.7),
      ]);
    case UniverseShape.blur:
      final eye = Path()
        ..moveTo(14, 100)
        ..quadraticBezierTo(100, 10, 186, 100)
        ..quadraticBezierTo(100, 190, 14, 100)
        ..close();
      final inner = Path()
        ..moveTo(34, 100)
        ..quadraticBezierTo(100, 32, 166, 100)
        ..quadraticBezierTo(100, 168, 34, 100)
        ..close();
      final shape = _u(_d(eye, inner), _c(100, 100, 24));
      return _u(_d(shape, _bar(36, 30, 164, 170, 26)), _bar(36, 30, 164, 170, 11));
    case UniverseShape.clock:
      return _all([
        for (var i = 0; i < 12; i++) _arc(100, 100, 86, 12, i * math.pi / 6, math.pi / 9),
        _bar(100, 100, 100, 52, 12),
        _bar(100, 100, 132, 118, 12),
      ]);
    case UniverseShape.spark:
      return _all([_star(88, 110, 76), _star(156, 44, 28), _star(160, 156, 18)]);
    case UniverseShape.play:
      return _all([
        _frame(40, 12, 120, 176, 24, 10),
        _poly([82, 66, 82, 134, 134, 100]),
        _rr(12, 60, 12, 50, 6),
        _rr(176, 90, 12, 50, 6),
      ]);
    case UniverseShape.chat:
      final back = _u(_frame(70, 70, 116, 90, 24, 10), _poly([150, 150, 176, 184, 128, 156]));
      final front = _u(_rr(14, 22, 120, 92, 24), _poly([36, 104, 30, 138, 66, 110]));
      final letters = _all([
        _bar(52, 92, 74, 44, 10),
        _bar(74, 44, 96, 92, 10),
        _bar(60, 76, 88, 76, 9),
      ]);
      return _u(_d(back, _rr(6, 14, 136, 108, 30)), _d(front, letters));
    case UniverseShape.shield:
      final sh = Path()
        ..moveTo(100, 14)
        ..lineTo(172, 42)
        ..lineTo(172, 96)
        ..cubicTo(172, 140, 140, 170, 100, 188)
        ..cubicTo(60, 170, 28, 140, 28, 96)
        ..lineTo(28, 42)
        ..close();
      return _d(sh, _u(_bar(68, 100, 90, 124, 16), _bar(90, 124, 134, 74, 16)));
    case UniverseShape.waves:
      return _u(_wave(76, 20), _wave(126, 20));
    case UniverseShape.rings:
      return _all([_ring(100, 68, 48, 11), _ring(68, 124, 48, 11), _ring(132, 124, 48, 11)]);
    default:
      return _all([
        _bar(84, 24, 62, 176, 20),
        _bar(138, 24, 116, 176, 20),
        _bar(34, 74, 170, 74, 20),
        _bar(28, 126, 164, 126, 20),
      ]);
  }
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter(this.figures, this.progress, this.time, this.beat, this.still) : super(repaint: Listenable.merge([progress, time]));

  final List<UniverseFigure> figures;
  final ValueListenable<double> progress;
  final ValueListenable<double> time;
  final ValueListenable<double> beat;
  final bool still;

  static final Float32List _seed = () {
    final r = math.Random(99);
    return Float32List.fromList([for (var i = 0; i < _n * 3; i++) r.nextDouble()]);
  }();
  static final _buckets = List.generate(10, (_) => Float32List(_n * 2));
  static final _counts = List.filled(10, 0);
  static final _paint = Paint()..strokeCap = StrokeCap.round;

  void _project(UniverseFigure f, _Cloud c, int i, Size size, double t, double pulse, Float32List out, int o) {
    final x = c.pts[i * 3], y = c.pts[i * 3 + 1], z = c.pts[i * 3 + 2];
    if (f.shape == UniverseShape.dust) {
      out[o] = (x * .5 + .5) * size.width + math.sin(t * .4 + z * 9) * 8;
      out[o + 1] = (y * .5 + .5) * size.height + math.cos(t * .3 + z * 7) * 8;
      return;
    }
    final s = size.shortestSide * f.scale * (1 + .035 * pulse);
    double px, py;
    if (c.spin) {
      final a = t * .45, ca = math.cos(a), sa = math.sin(a);
      final nx = x * ca - z * sa, nz = x * sa + z * ca;
      final planet = f.shape == UniverseShape.planet;
      final tilt = planet ? .42 : .25;
      final ny = y * math.cos(tilt) - nz * math.sin(tilt);
      final roll = planet ? -.28 : 0.0;
      px = nx * math.cos(roll) - ny * math.sin(roll);
      py = nx * math.sin(roll) + ny * math.cos(roll);
    } else {
      // Balanceo suave que da volumen holográfico a las figuras planas.
      final a = math.sin(t * .9) * .32;
      px = x * math.cos(a) + z * math.sin(a);
      py = y + math.sin(t * 1.1) * .025;
    }
    out[o] = f.center.dx * size.width + px * s;
    out[o + 1] = f.center.dy * size.height + py * s;
  }

  static Color _at(List<Color> stops, double v) {
    final x = v.clamp(0.0, 1.0) * (stops.length - 1);
    final a = math.min(stops.length - 2, x.floor());
    return Color.lerp(stops[a], stops[a + 1], x - a)!;
  }

  static final Float32List _tmp = Float32List(4);

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value.clamp(0.0, figures.length - 1.0);
    var ia = p.floor();
    var ib = math.min(figures.length - 1, ia + 1);
    var m = p - ia;
    if (still) {
      ia = ib = p.round();
      m = 0;
    }
    final fa = figures[ia], fb = figures[ib];
    final ca = _cloud(fa.shape), cb = _cloud(fb.shape);
    final t = still ? .6 : time.value;
    final pulse = still ? 0.0 : beat.value;
    final opacity = ui.lerpDouble(fa.opacity, fb.opacity, m)!;

    final gx = ui.lerpDouble(fa.center.dx, fb.center.dx, m)! * size.width;
    final gy = ui.lerpDouble(fa.center.dy, fb.center.dy, m)! * size.height;
    final tone = UniverseTone.lerp(fa.tone, fb.tone, m);
    final glow = tone.stops[1];
    final radius = size.shortestSide * (.75 + .06 * pulse);
    canvas.drawCircle(
      Offset(gx, gy),
      radius,
      Paint()
        ..shader = RadialGradient(colors: [Tx.alpha(glow, (.26 + .06 * pulse) * math.max(.4, opacity)), Tx.alpha(glow, 0)])
            .createShader(Rect.fromCircle(center: Offset(gx, gy), radius: radius)),
    );
    if (opacity <= .01) return;

    final move = fb.move;
    final reach = size.shortestSide;
    _counts.fillRange(0, 10, 0);
    for (var i = 0; i < _n; i++) {
      _project(fa, ca, i, size, t, pulse, _tmp, 0);
      var x = _tmp[0], y = _tmp[1];
      final r = _seed[i * 3];
      if (m > 0) {
        _project(fb, cb, i, size, t, pulse, _tmp, 2);
        final tx = _tmp[2], ty = _tmp[3];
        final r2 = _seed[i * 3 + 1], r3 = _seed[i * 3 + 2];
        final delay = switch (move) {
          UniverseMove.sweep => (tx / size.width).clamp(0.0, 1.0) * .4 + r * .08,
          UniverseMove.wave => (ty / size.height).clamp(0.0, 1.0) * .4 + r * .08,
          _ => r * .3,
        };
        final local = ((m - delay) / (1 - .48)).clamp(0.0, 1.0);
        final e = Curves.easeInOutCubic.transform(local);
        final arc = math.sin(local * math.pi);
        x += (tx - x) * e;
        y += (ty - y) * e;
        switch (move) {
          case UniverseMove.swirl:
            final ang = r3 * math.pi * 2 + local * 3;
            final d = arc * (20 + 60 * r2);
            x += math.cos(ang) * d;
            y += math.sin(ang) * d;
          case UniverseMove.burst:
            final dx = x - gx, dy = y - gy;
            final len = math.sqrt(dx * dx + dy * dy) + 1;
            final d = arc * reach * (.18 + .32 * r2);
            x += dx / len * d;
            y += dy / len * d;
          case UniverseMove.sweep:
            x -= arc * reach * (.2 + .2 * r2);
            y += arc * (r3 - .5) * 50;
          case UniverseMove.wave:
            y += arc * math.sin(x / reach * 9 + local * 6) * 46;
            x += arc * (r2 - .5) * 30;
        }
      }
      // Barrido holográfico que recorre la figura.
      final band = (x / size.width * .7 + y / size.height * .5 + t * .08 + r * .15) % 1;
      final b = (band * 10).floor().clamp(0, 9);
      final k = _counts[b]++ * 2;
      _buckets[b][k] = x;
      _buckets[b][k + 1] = y;
    }
    final dot = (size.shortestSide / 190).clamp(1.6, 2.6);
    for (var b = 0; b < 10; b++) {
      if (_counts[b] == 0) continue;
      final color = _at(tone.stops, b / 9);
      final pts = Float32List.sublistView(_buckets[b], 0, _counts[b] * 2);
      _paint
        ..color = Tx.alpha(color, (.12 + .05 * pulse) * opacity)
        ..strokeWidth = dot * 3.2;
      canvas.drawRawPoints(ui.PointMode.points, pts, _paint);
      _paint
        ..color = Tx.alpha(color, .9 * opacity)
        ..strokeWidth = dot;
      canvas.drawRawPoints(ui.PointMode.points, pts, _paint);
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.figures != figures || old.still != still;
}
