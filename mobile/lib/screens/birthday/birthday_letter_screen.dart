import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/haptics.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';

class _Design {
  const _Design(this.a, this.b, this.motif, this.icon, {this.darkPaper = false, this.radius = 24});

  final Color a;
  final Color b;
  final int motif;
  final IconData icon;
  final bool darkPaper;
  final double radius;
}

const birthdayNotes = <(String, String)>[
  ('Un año más brillando', 'Hoy es tu día y quisimos detenernos un momento para darte las gracias por estar aquí. Que este nuevo año te traiga gente buena, risas largas y motivos para celebrar cada día.'),
  ('Más sueños por cumplir', 'Cada vuelta al sol es una página en blanco. Ojalá este año te atrevas a escribir la historia que siempre imaginaste y la compartas con quienes más quieres.'),
  ('Gracias por ser tú', 'Tu forma de ver el mundo hace de TREVIX un lugar más bonito. Disfruta hoy de lo que te hace feliz y recibe todo el cariño que te mereces.'),
  ('Que sigan las aventuras', 'Los mejores recuerdos empiezan con un "vamos". Que este cumpleaños abra la puerta a viajes, amistades nuevas y momentos que quieras guardar para siempre.'),
  ('Hoy celebramos contigo', 'Sopla las velas y pide un deseo grande. Estamos aquí para acompañarte en todo lo que viene, en los días brillantes y también en los tranquilos.'),
  ('Luz para tu camino', 'Has llegado lejos y todavía queda mucho por descubrir. Que encuentres calma, inspiración y la fuerza para seguir creciendo a tu propio ritmo.'),
  ('Un día para ti', 'Tómate un descanso, rodéate de tu gente favorita y sonríe sin motivo. Hoy el mundo puede esperar un poco mientras tú disfrutas.'),
  ('Mucho por descubrir', 'Que este año te sorprenda con cosas hermosas, conversaciones que cambien tu día y personas que se queden cerca. Nos alegra caminar a tu lado.'),
];

/// Sobre animado que se abre y muestra la carta de cumpleaños.
class BirthdayLetterScreen extends StatefulWidget {
  const BirthdayLetterScreen({super.key, required this.id, this.preview, this.startOpen = false});

  final int id;

  /// Datos fijos para las vistas previas.
  final Json? preview;
  final bool startOpen;

  @override
  State<BirthdayLetterScreen> createState() => _BirthdayLetterScreenState();
}

class _BirthdayLetterScreenState extends State<BirthdayLetterScreen> with TickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  late final AnimationController _confetti = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  Json? _data;
  Object? _error;

  static List<_Design> get _designs => [
        _Design(Tx.brandColors.mid, Tx.brandColors.secondary, 0, CupertinoIcons.sparkles),
        _Design(Tx.pink, Tx.warning, 1, CupertinoIcons.gift_fill, radius: 30),
        _Design(Tx.cyan, Tx.blue, 2, CupertinoIcons.star_fill, darkPaper: true),
        _Design(Tx.success, Tx.cyan, 3, CupertinoIcons.heart_fill, radius: 18),
        _Design(Tx.warning, Tx.danger, 4, CupertinoIcons.sun_max_fill, radius: 28),
        _Design(Tx.purple, Tx.pink, 5, CupertinoIcons.moon_stars_fill, darkPaper: true, radius: 20),
      ];

  @override
  void initState() {
    super.initState();
    _data = widget.preview;
    if (_data == null) {
      _load();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ready());
    }
  }

  @override
  void dispose() {
    _open.dispose();
    _bob.dispose();
    _confetti.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await api.get('me/birthday/${widget.id}');
      if (!mounted) return;
      setState(() => _data = res.map);
      _ready();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _ready() {
    if (!mounted) return;
    if (widget.startOpen) {
      _open.value = 1;
      if (widget.preview != null) _confetti.value = .35;
      return;
    }
    if (!Appearance.motionReduced(context)) _bob.repeat(reverse: true);
  }

  void _reveal() {
    if (_open.value > 0 || _data == null) return;
    _bob.stop();
    TxHaptic.tap();
    if (Appearance.motionReduced(context)) {
      _open.value = 1;
      return;
    }
    _open.forward();
    Future<void>.delayed(const Duration(milliseconds: 650), () {
      if (mounted) _confetti.forward(from: 0);
    });
  }

  double _phase(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((_open.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null && _error != null) {
      return Scaffold(appBar: GlassBar(title: tr('Feliz cumpleaños')), body: ErrorState(error: _error!, onRetry: _load));
    }
    final designs = _designs;
    final d = designs[asInt(data?['design']) % designs.length];
    return TxDark.scope(
      context,
      Scaffold(
        backgroundColor: TxDark.bg,
        body: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _Backdrop(d))),
          SafeArea(
            child: data == null
                ? const Center(child: CupertinoActivityIndicator(color: Colors.white))
                : AnimatedBuilder(
                    animation: Listenable.merge([_open, _bob]),
                    builder: (context, _) => Stack(children: [
                      if (_open.value < .8) Positioned.fill(child: _envelope(d, data)),
                      if (_open.value > .35) Positioned.fill(child: _letter(d, data)),
                    ]),
                  ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confetti,
                builder: (_, __) => _confetti.value <= 0 || _confetti.value >= 1
                    ? const SizedBox.shrink()
                    : CustomPaint(painter: _ConfettiPainter(_confetti.value, d)),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: IconButton(
                  style: IconButton.styleFrom(backgroundColor: Colors.black.withAlpha(80)),
                  tooltip: tr('Cerrar'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 20),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _envelope(_Design d, Json data) {
    final flap = _phase(0, .35, Curves.easeInOut);
    final lift = _phase(.25, .6);
    final gone = _phase(.45, .8, Curves.easeIn);
    final bob = Curves.easeInOut.transform(_bob.value) * 8;
    return Opacity(
      opacity: 1 - gone,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Opacity(
            opacity: 1 - flap,
            child: Column(children: [
              Text(tr('Tienes una carta'), style: TxDark.display(26, color: Colors.white)),
              const SizedBox(height: 6),
              Text(tr('Para {name}', {'name': asStr(data['name'])}), style: TxDark.body(15, color: Colors.white70)),
            ]),
          ),
          const SizedBox(height: 36),
          GestureDetector(
            onTap: _reveal,
            child: Transform.translate(
              offset: Offset(0, bob + gone * 80 + lift * 20),
              child: SizedBox(width: 290, height: 196, child: CustomPaint(painter: _EnvelopePainter(d, flap: flap, lift: lift))),
            ),
          ),
          const SizedBox(height: 40),
          Opacity(
            opacity: 1 - flap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48),
              child: GradientButton(label: tr('Abrir mi carta'), icon: CupertinoIcons.envelope_open_fill, onPressed: _reveal),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _letter(_Design d, Json data) {
    final t = _phase(.35, 1, Curves.easeOutBack);
    final fade = _phase(.35, .6, Curves.easeOut);
    final note = birthdayNotes[asInt(data['note']) % birthdayNotes.length];
    final paper = d.darkPaper ? Color.lerp(TxDark.surface2, d.a, .14)! : Color.lerp(Colors.white, d.a, .05)!;
    final ink = d.darkPaper ? Colors.white : Color.lerp(Colors.black, d.a, .25)!;
    final soft = ink.withAlpha(d.darkPaper ? 205 : 190);
    return Opacity(
      opacity: fade,
      child: Transform.translate(
        offset: Offset(0, (1 - t) * 120),
        child: Transform.scale(
          scale: .82 + .18 * t,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 64, 22, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: paper,
                      borderRadius: BorderRadius.circular(d.radius),
                      border: Border.all(color: d.darkPaper ? d.a.withAlpha(120) : Colors.white, width: 1.5),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(
                        height: 132,
                        child: CustomPaint(
                          painter: _HeaderPainter(d),
                          child: Center(
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(color: Colors.white.withAlpha(46), shape: BoxShape.circle, border: Border.all(color: Colors.white54)),
                              child: Icon(d.icon, color: Colors.white, size: 30),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                        child: Column(children: [
                          Text(tr('¡Feliz cumpleaños!'), textAlign: TextAlign.center, style: Tx.display(24, color: ink)),
                          const SizedBox(height: 4),
                          Text(asStr(data['name']), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: Tx.display(30, color: d.darkPaper ? Color.lerp(d.b, Colors.white, .45)! : Color.lerp(d.a, Colors.black, .25)!)),
                          const SizedBox(height: 16),
                          Text(tr(note.$1), textAlign: TextAlign.center, style: Tx.body(16, weight: FontWeight.w700, color: ink)),
                          const SizedBox(height: 8),
                          Text(tr(note.$2), textAlign: TextAlign.center, style: Tx.body(15.5, color: soft, height: 1.5)),
                          const SizedBox(height: 22),
                          Container(height: 1, color: ink.withAlpha(30)),
                          const SizedBox(height: 14),
                          Row(children: [
                            const TrevixLogo(size: 30),
                            const SizedBox(width: 10),
                            Expanded(child: Text(tr('Con cariño, tu equipo TREVIX'), style: Tx.body(13, weight: FontWeight.w600, color: soft))),
                            Text('${asInt(data['year'])}', style: Tx.body(13, weight: FontWeight.w700, color: soft)),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 20),
                  GradientButton(label: tr('¡Gracias!'), onPressed: () => Navigator.of(context).maybePop()),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Backdrop extends CustomPainter {
  _Backdrop(this.d);

  final _Design d;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = TxDark.bg);
    for (final (c, color, r) in [(Offset(size.width * .15, size.height * .12), d.a, .8), (Offset(size.width * .9, size.height * .85), d.b, .9)]) {
      final radius = size.width * r;
      canvas.drawCircle(c, radius, Paint()..shader = RadialGradient(colors: [color.withAlpha(110), color.withAlpha(0)]).createShader(Rect.fromCircle(center: c, radius: radius)));
    }
    final rnd = math.Random(d.motif + 7);
    final dot = Paint()..color = Colors.white.withAlpha(40);
    for (var i = 0; i < 46; i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height), .8 + rnd.nextDouble() * 1.6, dot);
    }
  }

  @override
  bool shouldRepaint(_Backdrop old) => old.d.motif != d.motif;
}

class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(this.d, {required this.flap, required this.lift});

  final _Design d;
  final double flap;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    final body = RRect.fromRectAndRadius(rect, const Radius.circular(18));
    final back = Color.lerp(d.a, Colors.black, .3)!;
    canvas.drawRRect(body, Paint()..color = back);

    final tip = h * .58 * (1 - 2 * flap);
    final flapPath = Path()
      ..moveTo(4, 2)
      ..lineTo(w - 4, 2)
      ..lineTo(w / 2, tip)
      ..close();
    final flapPaint = Paint()..color = Color.lerp(d.a, Colors.white, .12)!;
    if (tip < 0) canvas.drawPath(flapPath, flapPaint);

    final paperTop = 18 - lift * 70;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(18, paperTop, w - 36, h - 36), const Radius.circular(10)),
      Paint()..color = Colors.white,
    );
    final line = Paint()
      ..color = d.a.withAlpha(120)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(Offset(40, paperTop + 26 + i * 16), Offset(i == 2 ? w * .55 : w - 40, paperTop + 26 + i * 16), line);
    }

    canvas.save();
    canvas.clipRRect(body);
    final front = Path()
      ..moveTo(0, 4)
      ..lineTo(w / 2, h * .55)
      ..lineTo(w, 4)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(front, Paint()..shader = LinearGradient(colors: [d.a, d.b], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(rect));
    final bottom = Path()
      ..moveTo(0, h)
      ..lineTo(w / 2, h * .5)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(bottom, Paint()..color = Colors.white.withAlpha(28));
    canvas.restore();

    if (tip >= 0) {
      canvas.drawPath(flapPath, flapPaint);
      final seal = Offset(w / 2, tip - 4);
      canvas.drawCircle(seal, 22, Paint()..color = Color.lerp(d.b, Colors.black, .25)!);
      canvas.drawCircle(seal, 17, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white70);
      final text = TextPainter(
        text: TextSpan(text: '#', style: TxDark.display(20, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, seal - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) => old.flap != flap || old.lift != lift || old.d.motif != d.motif;
}

class _HeaderPainter extends CustomPainter {
  _HeaderPainter(this.d);

  final _Design d;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: [d.a, d.b], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(rect));
    final w = size.width, h = size.height;
    final fill = Paint()..color = Colors.white.withAlpha(46);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withAlpha(70);
    final rnd = math.Random(d.motif * 31 + 3);
    switch (d.motif) {
      case 0: // Globos
        for (var i = 0; i < 7; i++) {
          final c = Offset(w * (.06 + i * .15), 24 + rnd.nextDouble() * 60);
          canvas.drawLine(c, c + const Offset(-4, 40), stroke);
          canvas.drawOval(Rect.fromCenter(center: c, width: 26, height: 32), fill..color = Colors.white.withAlpha(60));
        }
      case 1: // Banderines
        for (var row = 0; row < 2; row++) {
          final y = 10.0 + row * 58;
          for (var x = -10.0; x < w; x += 34) {
            canvas.drawPath(Path()
              ..moveTo(x, y + (x / w) * 10)
              ..lineTo(x + 28, y + ((x + 28) / w) * 10)
              ..lineTo(x + 14, y + 26)
              ..close(), fill);
          }
        }
      case 2: // Ondas
        for (var i = 0; i < 6; i++) {
          final p = Path()..moveTo(0, 20.0 + i * 20);
          for (var x = 0.0; x <= w; x += 8) {
            p.lineTo(x, 20 + i * 20 + math.sin(x / 28 + i) * 7);
          }
          canvas.drawPath(p, stroke);
        }
      case 3: // Confeti
        for (var i = 0; i < 70; i++) {
          canvas.save();
          canvas.translate(rnd.nextDouble() * w, rnd.nextDouble() * h);
          canvas.rotate(rnd.nextDouble() * math.pi);
          canvas.drawRect(const Rect.fromLTWH(-4, -1.5, 8, 3), Paint()..color = Colors.white.withAlpha(90));
          canvas.restore();
        }
      case 4: // Rayos
        final c = Offset(w / 2, h / 2);
        for (var i = 0; i < 18; i++) {
          final a = i * math.pi / 9;
          canvas.drawPath(Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + math.cos(a) * w, c.dy + math.sin(a) * w)
            ..lineTo(c.dx + math.cos(a + .14) * w, c.dy + math.sin(a + .14) * w)
            ..close(), Paint()..color = Colors.white.withAlpha(26));
        }
      default: // Estrellas
        for (var i = 0; i < 26; i++) {
          final c = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          final r = 2 + rnd.nextDouble() * 5;
          canvas.drawPath(Path()
            ..moveTo(c.dx, c.dy - r)
            ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
            ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
            ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
            ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
            ..close(), Paint()..color = Colors.white.withAlpha(150));
        }
    }
  }

  @override
  bool shouldRepaint(_HeaderPainter old) => old.d.motif != d.motif;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.d);

  final double t;
  final _Design d;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(42);
    final colors = [d.a, d.b, Tx.warning, Tx.cyan, Tx.pink, Colors.white];
    final fade = t > .75 ? (1 - t) / .25 : 1.0;
    for (var i = 0; i < 110; i++) {
      final left = i.isEven;
      final vx = (left ? 1 : -1) * (.3 + rnd.nextDouble() * .9) * size.width;
      final vy = -(.6 + rnd.nextDouble() * .7) * size.height;
      final delay = rnd.nextDouble() * .12;
      final p = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      final origin = Offset(left ? 0 : size.width, size.height * .62);
      final x = origin.dx + vx * p * .8 + math.sin(p * 10 + i) * 10;
      final y = origin.dy + vy * p + size.height * 1.35 * p * p;
      final paint = Paint()..color = colors[i % colors.length].withAlpha((255 * fade).round());
      final spin = rnd.nextDouble() * 6;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(spin + p * 9);
      canvas.scale(1, math.cos(p * 14 + i).abs() * .8 + .2);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2.5, 8, 5), const Radius.circular(1)), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
