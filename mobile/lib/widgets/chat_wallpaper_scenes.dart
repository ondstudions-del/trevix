import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

enum WallpaperStyle { mesh, waves, silk, glass, topo, halo, dune, nebula, cosmos, peaks, orbs, city }

/// Fondo moderno o 3D dibujado con código.
class WallpaperScene {
  const WallpaperScene(this.style, this.colors, {this.light = false});

  final WallpaperStyle style;
  final List<Color> colors;
  final bool light;

  bool get depth => style.index >= WallpaperStyle.cosmos.index;

  static const all = <String, WallpaperScene>{
    'mesh_iris': WallpaperScene(WallpaperStyle.mesh, [Color(0xFF16122E), Color(0xFF6D4AFF), Color(0xFF2F7CF6), Color(0xFFC056D6)]),
    'waves_tide': WallpaperScene(WallpaperStyle.waves, [Color(0xFF06181F), Color(0xFF0B3A47), Color(0xFF147887), Color(0xFF5ED6D0)]),
    'silk_rose': WallpaperScene(WallpaperStyle.silk, [Color(0xFFFCE7EF), Color(0xFFF6B8D0), Color(0xFFE59BC0), Color(0xFFFFFFFF)], light: true),
    'silk_onyx': WallpaperScene(WallpaperStyle.silk, [Color(0xFF0B0B0F), Color(0xFF2A2A33), Color(0xFF4B4A5C), Color(0xFF8C8AA6)]),
    'glass_prism': WallpaperScene(WallpaperStyle.glass, [Color(0xFF0F1426), Color(0xFF3B82F6), Color(0xFF22D3EE), Color(0xFFA855F7)]),
    'topo_sage': WallpaperScene(WallpaperStyle.topo, [Color(0xFFE7EFE6), Color(0xFFD3E3D2), Color(0xFF7FA88A), Color(0xFF4F7F60)], light: true),
    'topo_night': WallpaperScene(WallpaperStyle.topo, [Color(0xFF0C1014), Color(0xFF17202A), Color(0xFF3FA7A0), Color(0xFF6B8CFF)]),
    'halo_solar': WallpaperScene(WallpaperStyle.halo, [Color(0xFF1A0C0A), Color(0xFFFF7A2F), Color(0xFFFFC857), Color(0xFFB4263A)]),
    'halo_lunar': WallpaperScene(WallpaperStyle.halo, [Color(0xFF0B0E1A), Color(0xFFC7D2FE), Color(0xFFFFFFFF), Color(0xFF4558C8)]),
    'grain_dune': WallpaperScene(WallpaperStyle.dune, [Color(0xFFF6EBDD), Color(0xFFE9D2B8), Color(0xFFDDBB98), Color(0xFFCFA683)], light: true),
    'nebula': WallpaperScene(WallpaperStyle.nebula, [Color(0xFF07060F), Color(0xFF7C3AED), Color(0xFFDB2777), Color(0xFF0EA5E9)]),
    'mint_mist': WallpaperScene(WallpaperStyle.mesh, [Color(0xFFE9F7F2), Color(0xFF9EE6CC), Color(0xFFB6DCF7), Color(0xFFF3F0C8)], light: true),
    'depth_cosmos': WallpaperScene(WallpaperStyle.cosmos, [Color(0xFF05060F), Color(0xFF3B2C85), Color(0xFF7C6CFF), Color(0xFF22D3EE)]),
    'depth_peaks': WallpaperScene(WallpaperStyle.peaks, [Color(0xFF2A1B4A), Color(0xFFE2798B), Color(0xFF3A2E6E), Color(0xFF120F26)]),
    'depth_orbs': WallpaperScene(WallpaperStyle.orbs, [Color(0xFF0D1020), Color(0xFF8B5CF6), Color(0xFF2563EB), Color(0xFF22D3EE)]),
    'depth_city': WallpaperScene(WallpaperStyle.city, [Color(0xFF0B1026), Color(0xFF3B2A6B), Color(0xFF1A1F3D), Color(0xFFFBBF24)]),
  };

  Widget paint({ValueListenable<Offset>? tilt, bool compact = false}) =>
      CustomPaint(painter: _ScenePainter(this, tilt, compact), size: Size.infinite);
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.tilt, this.compact) : super(repaint: tilt);

  final WallpaperScene scene;
  final ValueListenable<Offset>? tilt;
  final bool compact;

  List<Color> get c => scene.colors;
  Color _a(Color color, double a) => color.withValues(alpha: a.clamp(0.0, 1.0));

  void _blob(Canvas canvas, Offset at, double r, Color color, double a) {
    if (r <= 0) return;
    final rect = Rect.fromCircle(center: at, radius: r);
    canvas.drawRect(rect, Paint()..shader = RadialGradient(colors: [_a(color, a), _a(color, 0)]).createShader(rect));
  }

  void _linear(Canvas canvas, Rect r, List<Color> colors, {Alignment begin = Alignment.topCenter, Alignment end = Alignment.bottomCenter}) {
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: begin, end: end, colors: colors).createShader(r));
  }

  /// Desplaza una capa según su profundidad: las cercanas se mueven más.
  void _layer(Canvas canvas, double depth, VoidCallback draw) {
    final t = tilt?.value ?? Offset.zero;
    canvas.save();
    canvas.translate(t.dx * 26 * depth, t.dy * 20 * depth);
    draw();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, m = math.max(w, h);
    final full = Offset.zero & s;
    canvas.save();
    canvas.clipRect(full);
    canvas.drawRect(full, Paint()..color = c[0]);
    final rnd = math.Random(scene.style.index * 31 + c[1].toARGB32());
    final u = math.min(w, h);

    switch (scene.style) {
      case WallpaperStyle.mesh:
        _blob(canvas, Offset(w * .1, h * .12), m * .6, c[1], .85);
        _blob(canvas, Offset(w * .95, h * .45), m * .55, c[2], .75);
        _blob(canvas, Offset(w * .2, h * .9), m * .6, c[3], .75);
      case WallpaperStyle.waves:
        _linear(canvas, full, [c[0], c[1]]);
        for (var i = 0; i < 9; i++) {
          final y0 = h * (.18 + i * .1);
          final path = Path()..moveTo(0, h);
          for (double x = 0; x <= w + 6; x += math.max(2, w / 60)) {
            path.lineTo(x, y0 + math.sin(x / w * 5 + i * .8) * h * .035 + math.sin(x / w * 11 + i) * h * .008);
          }
          path..lineTo(w, h)..close();
          final color = Color.lerp(c[2], c[0], i / 10)!;
          canvas.drawPath(path, Paint()..color = _a(color, .55));
          final edge = Path();
          var first = true;
          for (double x = 0; x <= w + 6; x += math.max(2, w / 60)) {
            final y = y0 + math.sin(x / w * 5 + i * .8) * h * .035 + math.sin(x / w * 11 + i) * h * .008;
            first ? edge.moveTo(x, y) : edge.lineTo(x, y);
            first = false;
          }
          canvas.drawPath(edge, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = compact ? .6 : 1.2
            ..color = _a(c[3], .28));
        }
      case WallpaperStyle.silk:
        _linear(canvas, full, [c[0], c[1], c[0]], begin: Alignment.topLeft, end: Alignment.bottomRight);
        for (var i = 0; i < 7; i++) {
          final o = -h * .2 + i * h * .2;
          final path = Path()
            ..moveTo(-w * .2, o + h * .3)
            ..cubicTo(w * .3, o - h * .15, w * .6, o + h * .5, w * 1.2, o)
            ..lineTo(w * 1.2, o + h * .16)
            ..cubicTo(w * .65, o + h * .62, w * .3, o + h * .05, -w * .2, o + h * .46)
            ..close();
          final b = path.getBounds();
          canvas.drawPath(path, Paint()
            ..shader = LinearGradient(colors: [_a(c[3], .0), _a(c[3], scene.light ? .7 : .32), _a(c[2], .45), _a(c[1], 0)], stops: const [0, .35, .65, 1]).createShader(b));
        }
      case WallpaperStyle.glass:
        _blob(canvas, Offset(w * .25, h * .2), m * .45, c[1], .55);
        _blob(canvas, Offset(w * .85, h * .7), m * .45, c[3], .5);
        _blob(canvas, Offset(w * .3, h * .6), m * .3, c[2], .35);
        final panels = [
          Rect.fromLTWH(w * -.1, h * .08, w * .75, h * .3),
          Rect.fromLTWH(w * .4, h * .28, w * .75, h * .36),
          Rect.fromLTWH(w * .02, h * .58, w * .7, h * .34),
        ];
        for (final r in panels) {
          final rr = RRect.fromRectAndRadius(r, Radius.circular(u * .12));
          canvas.drawRRect(rr, Paint()
            ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_a(Colors.white, .16), _a(Colors.white, .03)]).createShader(r));
          canvas.drawRRect(rr, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = compact ? .6 : 1.2
            ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_a(Colors.white, .55), _a(Colors.white, .05)]).createShader(r));
        }
      case WallpaperStyle.topo:
        _linear(canvas, full, [c[0], c[1]]);
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? .5 : 1.1;
        for (final (cx, cy, seed) in [(.2, .2, 1.0), (.85, .55, 2.3), (.25, .88, 4.1)]) {
          final rings = compact ? 7 : 13;
          for (var k = 1; k <= rings; k++) {
            final r = u * .05 * k * (13 / rings);
            final path = Path();
            for (var i = 0; i <= 72; i++) {
              final a = i / 72 * math.pi * 2;
              final rr = r * (1 + .13 * math.sin(a * 3 + seed + k * .12) + .07 * math.sin(a * 5 - seed));
              final p = Offset(w * cx + math.cos(a) * rr, h * cy + math.sin(a) * rr * 1.15);
              i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
            }
            stroke.color = _a(Color.lerp(c[2], c[3], k / rings)!, scene.light ? .38 : .3);
            canvas.drawPath(path, stroke);
          }
        }
      case WallpaperStyle.halo:
        final at = Offset(w * .72, h * .24);
        _blob(canvas, at, m * .75, c[3], .6);
        _blob(canvas, at, m * .4, c[1], .55);
        _blob(canvas, Offset(w * .1, h * .95), m * .5, c[3], .35);
        final r = u * .22;
        canvas.drawCircle(at, r, Paint()..color = _a(c[0], .92));
        canvas.drawCircle(at, r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 1 : 2.4
          ..shader = SweepGradient(colors: [_a(c[2], .95), _a(c[1], .2), _a(c[2], .95)]).createShader(Rect.fromCircle(center: at, radius: r)));
        for (var i = 1; i <= 3; i++) {
          canvas.drawCircle(at, r * (1 + i * .45), Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = _a(c[1], .16 - i * .04));
        }
      case WallpaperStyle.dune:
        _linear(canvas, full, [c[0], c[1]]);
        _blob(canvas, Offset(w * .75, h * .16), u * .5, Colors.white, .8);
        for (var i = 0; i < 4; i++) {
          final y = h * (.42 + i * .15);
          final path = Path()
            ..moveTo(0, y + (i.isEven ? 0 : h * .06))
            ..quadraticBezierTo(w * .3, y - h * .12, w * .55, y)
            ..quadraticBezierTo(w * .8, y + h * .1, w, y - h * .02)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close();
          final color = Color.lerp(c[1], c[3], i / 3)!;
          canvas.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color, _a(Color.lerp(color, Colors.white, .35)!, 1)]).createShader(path.getBounds()));
        }
        if (!compact) {
          final dot = Paint()..color = _a(const Color(0xFF7A5534), .08);
          for (var i = 0; i < 700; i++) {
            canvas.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h), .8, dot);
          }
        }
      case WallpaperStyle.nebula:
        _blob(canvas, Offset(w * .3, h * .3), m * .45, c[1], .5);
        _blob(canvas, Offset(w * .7, h * .55), m * .4, c[2], .35);
        _blob(canvas, Offset(w * .4, h * .8), m * .35, c[3], .3);
        final n = compact ? 30 : 160;
        for (var i = 0; i < n; i++) {
          canvas.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h), (compact ? .4 : .5) + rnd.nextDouble() * (compact ? .5 : 1.1), Paint()..color = _a(Colors.white, .2 + rnd.nextDouble() * .6));
        }
      case WallpaperStyle.cosmos:
        _layer(canvas, .15, () {
          _blob(canvas, Offset(w * .2, h * .25), m * .5, c[1], .7);
          _blob(canvas, Offset(w * .9, h * .8), m * .45, c[3], .22);
        });
        for (var l = 0; l < 3; l++) {
          _layer(canvas, .3 + l * .45, () {
            final n = (compact ? 14 : 70) - l * (compact ? 3 : 18);
            for (var i = 0; i < n; i++) {
              final p = Offset(-40 + rnd.nextDouble() * (w + 80), -40 + rnd.nextDouble() * (h + 80));
              final r = (.5 + l * .5 + rnd.nextDouble() * .7) * (compact ? .5 : 1);
              canvas.drawCircle(p, r, Paint()..color = _a(Colors.white, .35 + l * .2));
            }
          });
        }
        _layer(canvas, 1, () {
          final at = Offset(w * .74, h * .3);
          final r = u * .2;
          _blob(canvas, at, r * 1.8, c[2], .35);
          final ring = Rect.fromCenter(center: at, width: r * 3, height: r * .7);
          final ringPaint = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * .08
            ..color = _a(c[3], .6);
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.rotate(-.3);
          canvas.translate(-at.dx, -at.dy);
          canvas.drawArc(ring, math.pi, math.pi, false, ringPaint);
          canvas.restore();
          final body = Rect.fromCircle(center: at, radius: r);
          canvas.drawCircle(at, r, Paint()..shader = RadialGradient(center: const Alignment(-.45, -.45), colors: [Color.lerp(c[2], Colors.white, .3)!, c[2], c[1]]).createShader(body));
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.rotate(-.3);
          canvas.translate(-at.dx, -at.dy);
          canvas.drawArc(ring, 0, math.pi, false, ringPaint);
          canvas.restore();
        });
        _layer(canvas, 1.5, () {
          final at = Offset(w * .16, h * .68);
          final r = u * .06;
          canvas.drawCircle(at, r, Paint()..shader = RadialGradient(center: const Alignment(-.4, -.4), colors: [const Color(0xFFE0E7FF), const Color(0xFF6B7280)]).createShader(Rect.fromCircle(center: at, radius: r)));
        });
      case WallpaperStyle.peaks:
        _linear(canvas, full, [c[0], c[1], c[0]]);
        _layer(canvas, .15, () {
          final at = Offset(w * .5, h * .42);
          _blob(canvas, at, u * .7, const Color(0xFFFFC59E), .55);
          canvas.drawCircle(at, u * .16, Paint()..color = const Color(0xFFFFE2C4));
        });
        for (var l = 0; l < 4; l++) {
          _layer(canvas, .35 + l * .35, () {
            final base = h * (.48 + l * .12);
            const pad = 60.0;
            final path = Path()..moveTo(-pad, h + pad);
            const steps = 9;
            for (var i = 0; i <= steps; i++) {
              final x = -pad + (w + pad * 2) * i / steps;
              final peak = i.isEven ? rnd.nextDouble() * h * .05 : h * (.06 + rnd.nextDouble() * .08);
              path.lineTo(x, base - peak);
            }
            path..lineTo(w + pad, h + pad)..close();
            final color = Color.lerp(Color.lerp(c[2], c[1], .35), c[3], l / 3)!;
            canvas.drawPath(path, Paint()..color = color);
          });
        }
      case WallpaperStyle.orbs:
        _linear(canvas, full, [c[0], Color.lerp(c[0], c[2], .25)!]);
        _layer(canvas, .2, () => _blob(canvas, Offset(w * .5, h * .5), m * .6, c[1], .25));
        final count = compact ? 6 : 11;
        final orbs = [
          for (var i = 0; i < count; i++) (Offset(rnd.nextDouble() * w, rnd.nextDouble() * h), u * (.05 + rnd.nextDouble() * .14), c[1 + i % 3]),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        for (final (p, r, color) in orbs) {
          _layer(canvas, .3 + (r / u) * 7, () {
            canvas.drawCircle(p, r, Paint()
              ..shader = RadialGradient(center: const Alignment(-.4, -.45), radius: 1, colors: [
                Color.lerp(color, Colors.white, .55)!,
                color,
                Color.lerp(color, Colors.black, .6)!,
              ], stops: const [0, .45, 1]).createShader(Rect.fromCircle(center: p, radius: r)));
          });
        }
      case WallpaperStyle.city:
        _linear(canvas, full, [c[0], c[1], c[0]]);
        _layer(canvas, .1, () {
          for (var i = 0; i < (compact ? 12 : 60); i++) {
            canvas.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * .5), compact ? .5 : 1, Paint()..color = _a(Colors.white, .5));
          }
          canvas.drawCircle(Offset(w * .78, h * .16), u * .07, Paint()..color = const Color(0xFFF1F0FF));
        });
        for (var l = 0; l < 3; l++) {
          _layer(canvas, .35 + l * .55, () {
            final color = Color.lerp(Color.lerp(c[2], c[1], .6), const Color(0xFF07080F), l / 2)!;
            var x = -50.0;
            while (x < w + 50) {
              final bw = u * (.08 + l * .04 + rnd.nextDouble() * .08);
              final bh = h * (.18 + l * .04 + rnd.nextDouble() * .28);
              final top = h - bh;
              canvas.drawRect(Rect.fromLTWH(x, top, bw + 1, bh + 60), Paint()..color = color);
              final win = math.max(1.2, u * (.008 + l * .006));
              final lit = Paint()..color = _a(c[3], .18 + l * .14);
              for (var wy = top + win * 2; wy < h; wy += win * 3) {
                for (var wx = x + win; wx < x + bw - win; wx += win * 2.4) {
                  if (rnd.nextDouble() < .28) canvas.drawRect(Rect.fromLTWH(wx, wy, win, win * 1.3), lit);
                }
              }
              x += bw;
            }
          });
        }
    }

    // Velo suave para que los mensajes se lean bien.
    if (!compact) canvas.drawRect(full, Paint()..color = scene.light ? _a(Colors.white, .12) : _a(Colors.black, .18));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene || old.tilt != tilt || old.compact != compact;
}
