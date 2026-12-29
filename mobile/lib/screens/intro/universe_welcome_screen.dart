import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/appearance.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/logo.dart';
import 'universe_particles.dart';

/// Bienvenida a UNIVERSE 6.0 para quien ya tenía TREVIX instalado.
class UniverseWelcomeScreen extends StatefulWidget {
  const UniverseWelcomeScreen({super.key, this.initialPage = 0});

  final int initialPage;

  static int get pageCount => _scenes.length;

  static Iterable<String> get copy => [
        for (final s in _scenes) ...[s.kicker, if (s.kind != _Kind.title) s.title, s.text],
      ].where((t) => t.isNotEmpty);

  @override
  State<UniverseWelcomeScreen> createState() => _UniverseWelcomeScreenState();
}

enum _Kind { hello, title, feature, farewell, brands, close }

class _Scene {
  const _Scene(this.kind, this.shape, this.title, this.text, {this.kicker = '', this.live = false});

  final _Kind kind;
  final UniverseShape shape;
  final String title;
  final String text;
  final String kicker;
  final bool live;
}

const _scenes = [
  _Scene(_Kind.hello, UniverseShape.globe, '', 'Qué bueno verte de nuevo.'),
  _Scene(_Kind.title, UniverseShape.planet, 'TREVIX', 'Tu universo acaba de crecer. Te mostramos lo nuevo.', kicker: 'Te damos la bienvenida a'),
  _Scene(_Kind.feature, UniverseShape.glass, 'Estilo Liquid Glass',
      'Barras, botones y menús de cristal con animaciones más suaves. Lo activas y ajustas su transparencia en Apariencia.',
      kicker: 'Diseño'),
  _Scene(_Kind.feature, UniverseShape.feed, 'Un feed mejorado',
      'Carga más rápido, gasta menos datos y oculta las barras al bajar. Para ti aprende mejor lo que te gusta.',
      kicker: 'Inicio'),
  _Scene(_Kind.feature, UniverseShape.palette, '15 temas y estilos de grupos',
      'Personaliza tus grupos con nuevos temas, fondos 3D que se mueven al inclinar el teléfono y estilos de burbujas.',
      kicker: 'Grupos'),
  _Scene(_Kind.feature, UniverseShape.channels, 'Mejoras en los canales de TREVIX',
      'Invita a tus comunidades, usa GIF de perfil y portada, solicita la verificación y silencia las que quieras.',
      kicker: 'Comunidades'),
  _Scene(_Kind.feature, UniverseShape.live, 'Mejoras en los Lives',
      'Audio por el altavoz, giro de cámara durante el directo y notificaciones que te llevan al live activo.',
      kicker: 'En vivo', live: true),
  _Scene(_Kind.feature, UniverseShape.blur, 'Posts con desenfoque',
      'Oculta el texto y la imagen bajo partículas en movimiento. Un toque las dispersa y revela el contenido.',
      kicker: 'Publicaciones'),
  _Scene(_Kind.feature, UniverseShape.clock, 'Publicaciones temporales',
      'Comparte notas de 24 horas con el tiempo restante a la vista. Las respuestas solo las ves tú.',
      kicker: 'Publicaciones'),
  _Scene(_Kind.feature, UniverseShape.spark, 'Mejoras en IX, la IA de TREVIX',
      'Un chat renovado con accesos rápidos para resolver tus dudas, ayudarte a crear y traducir lo que lees.',
      kicker: 'Inteligencia artificial'),
  _Scene(_Kind.feature, UniverseShape.play, 'Fluidez en Reels y videos en grupos',
      'Los Reels cargan por adelantado. En los grupos, los videos se reproducen en la conversación y puedes editarlos después de enviarlos.',
      kicker: 'Video'),
  _Scene(_Kind.feature, UniverseShape.chat, 'Traductor de mensajes en tiempo real',
      'Cada persona escribe en su idioma y tú lees los mensajes en el tuyo, al instante, en chats y grupos.',
      kicker: 'Mensajes'),
  _Scene(_Kind.feature, UniverseShape.shield, 'Bloqueador de spam y respuestas automáticas',
      'El spam va a su propia carpeta y tus mensajes de bienvenida y ausencia responden por ti.',
      kicker: 'Mensajes'),
  _Scene(_Kind.farewell, UniverseShape.waves, 'Adiós, OND-S',
      'Gracias por acompañarnos en este camino. Hoy empieza una nueva etapa.',
      kicker: 'Despedida'),
  _Scene(_Kind.brands, UniverseShape.rings, 'Bienvenidos a casa',
      'La familia detrás de TREVIX se reúne bajo un mismo nombre.',
      kicker: 'Nueva etapa'),
  _Scene(_Kind.close, UniverseShape.hash, 'Tu universo te espera', 'Conecta. Comparte. Descubre.'),
];

const _headerHeight = 56.0;
const _footerHeight = 120.0;
const _artShare = .52;

LinearGradient _holo() {
  final b = Tx.brandColors;
  return LinearGradient(colors: [b.soft, b.mid, b.secondarySoft, b.tertiary]);
}

class _UniverseWelcomeScreenState extends State<UniverseWelcomeScreen> with TickerProviderStateMixin {
  late final PageController _page = PageController(initialPage: widget.initialPage);
  late final ValueNotifier<double> _progress = ValueNotifier(widget.initialPage.toDouble());
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
  late final AnimationController _scene = AnimationController(vsync: this, duration: _durationFor(widget.initialPage));
  late int _index = widget.initialPage;
  bool _still = false;
  bool _started = false;
  Timer? _warm;
  List<UniverseFigure> _figures = const [];
  Size? _figureSize;
  EdgeInsets? _figurePad;

  static Duration _durationFor(int i) => switch (_scenes[i].kind) {
        _Kind.farewell => const Duration(milliseconds: 4600),
        _Kind.brands => const Duration(milliseconds: 3000),
        _ => const Duration(milliseconds: 1300),
      };

  @override
  void initState() {
    super.initState();
    _page.addListener(() => _progress.value = _page.page ?? _index.toDouble());
    var next = 0;
    _warm = Timer.periodic(const Duration(milliseconds: 120), (t) {
      if (next >= _scenes.length) return t.cancel();
      UniverseParticles.warm(_scenes[next++].shape);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Appearance.motionReduced(context);
    if (_still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    if (!_started) {
      _started = true;
      _play();
      for (final a in const ['universe_onds', 'universe_ooodaaa', 'universe_studions', 'universe_odads']) {
        precacheImage(AssetImage('assets/icon/$a.png'), context);
      }
    }
  }

  void _play() {
    _scene.duration = _still ? const Duration(milliseconds: 260) : _durationFor(_index);
    _scene.forward(from: 0);
  }

  @override
  void dispose() {
    _warm?.cancel();
    _ticker.dispose();
    _page.dispose();
    _scene.dispose();
    _progress.dispose();
    _time.dispose();
    super.dispose();
  }

  void _next() {
    if (_index >= _scenes.length - 1) return _finish();
    if (_still) {
      _page.jumpToPage(_index + 1);
    } else {
      _page.animateToPage(_index + 1, duration: const Duration(milliseconds: 750), curve: Curves.easeInOutCubic);
    }
  }

  void _finish() {
    HapticFeedback.mediumImpact();
    context.read<AppState>().finishUniverseWelcome();
  }

  List<UniverseFigure> _layout(Size size, EdgeInsets pad) {
    if (size == _figureSize && pad == _figurePad) return _figures;
    _figureSize = size;
    _figurePad = pad;
    final top = pad.top + _headerHeight;
    final body = math.max(200.0, size.height - top - pad.bottom - _footerHeight);
    final art = body * _artShare;
    final artCenter = Offset(.5, (top + art / 2) / size.height);
    final short = size.shortestSide;
    final fit = math.min(size.width * .36, art * .46) / short;
    return _figures = [
      for (final s in _scenes)
        switch (s.kind) {
          _Kind.hello => UniverseFigure(s.shape, center: Offset(.5, (top + body * .42) / size.height), scale: math.min(size.width * .52, body * .4) / short, opacity: .28),
          _Kind.title => UniverseFigure(s.shape, center: artCenter, scale: math.min(size.width * .44, art * .62) / short),
          _Kind.farewell => UniverseFigure(s.shape, center: artCenter, scale: fit * .8, opacity: .5, dim: true),
          _Kind.brands => UniverseFigure(s.shape, center: Offset(.5, (top + body * .62) / size.height), scale: size.width * .5 / short, opacity: .14),
          _Kind.close => UniverseFigure(s.shape, center: artCenter, scale: fit * .9),
          _Kind.feature => UniverseFigure(s.shape, center: artCenter, scale: fit, live: s.live),
        },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _scenes.length - 1;
    final pad = MediaQuery.paddingOf(context);
    return TxDark.scope(
      context,
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: Tx.immersive,
        child: Scaffold(
          backgroundColor: TxDark.bg,
          body: LayoutBuilder(
            builder: (context, box) => Stack(children: [
              const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _DotGrid()))),
              Positioned.fill(
                child: UniverseParticles(figures: _layout(box.biggest, pad), progress: _progress, time: _time, still: _still),
              ),
              SafeArea(
                child: Column(children: [
                  SizedBox(
                    height: _headerHeight,
                    child: Row(children: [
                      const SizedBox(width: 22),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 260),
                        opacity: _index == 0 ? 0 : 1,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const TrevixLogo(size: 26),
                          const SizedBox(width: 9),
                          Text('TREVIX', style: TxDark.display(17).copyWith(letterSpacing: 1.6)),
                        ]),
                      ),
                      const Spacer(),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 220),
                        opacity: last ? 0 : 1,
                        child: IgnorePointer(ignoring: last, child: _SkipButton(onTap: _finish)),
                      ),
                      const SizedBox(width: 14),
                    ]),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _page,
                      itemCount: _scenes.length,
                      physics: const ClampingScrollPhysics(),
                      onPageChanged: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => _index = i);
                        _play();
                      },
                      itemBuilder: (_, i) => _PageFrame(
                        index: i,
                        progress: _progress,
                        still: _still,
                        child: _SceneView(
                          scene: _scenes[i],
                          animation: i == _index ? _scene : kAlwaysCompleteAnimation,
                          still: _still,
                          active: i == _index,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: _footerHeight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            _ProgressBar(progress: _progress, index: _index),
                            const SizedBox(height: 16),
                            GradientButton(
                              label: last ? tr('Entrar a TREVIX') : tr('Siguiente'),
                              height: 54,
                              onPressed: _next,
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = Text(tr('Omitir'), style: TxDark.body(14, weight: FontWeight.w600));
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Appearance.instance.liquidGlass
            ? LiquidGlassPress(child: MediaGlass(radius: 16, padding: padding, child: label))
            : Container(
                padding: padding,
                decoration: BoxDecoration(
                  color: Tx.alpha(TxDark.surface3, .85),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: TxDark.borderStrong),
                ),
                child: label,
              ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress, required this.index});

  final ValueNotifier<double> progress;
  final int index;

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    return Row(children: [
      Text(two(index + 1), style: TxDark.display(14)),
      Text(' / ${two(_scenes.length)}', style: TxDark.display(14, weight: FontWeight.w500, color: TxDark.subtle)),
      const SizedBox(width: 14),
      Expanded(
        child: Container(
          height: 4,
          decoration: BoxDecoration(color: TxDark.surface4, borderRadius: BorderRadius.circular(2)),
          alignment: Alignment.centerLeft,
          child: ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (_, p, child) => FractionallySizedBox(widthFactor: ((p + 1) / _scenes.length).clamp(0.0, 1.0), child: child),
            child: DecoratedBox(decoration: BoxDecoration(gradient: _holo(), borderRadius: BorderRadius.circular(2)), child: const SizedBox.expand()),
          ),
        ),
      ),
    ]);
  }
}

/// Desvanece la página al salir; con «Reducir movimiento» la deja quieta y solo la funde.
class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.index, required this.progress, required this.still, required this.child});

  final int index;
  final ValueNotifier<double> progress;
  final bool still;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: progress,
        child: child,
        builder: (context, p, child) {
          final d = (index - p).clamp(-1.0, 1.0);
          final w = MediaQuery.sizeOf(context).width;
          return Opacity(
            opacity: (1 - d.abs() * (still ? 1 : 1.3)).clamp(0.0, 1.0),
            child: Transform.translate(offset: Offset(-d * w * (still ? 1 : .35), 0), child: child),
          );
        },
      );
}

class _DotGrid extends CustomPainter {
  const _DotGrid();

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 24.0;
    final cols = (size.width / gap).ceil() + 1, rows = (size.height / gap).ceil() + 1;
    final pts = Float32List(cols * rows * 2);
    var k = 0;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        pts[k++] = x * gap + 6;
        pts[k++] = y * gap + 6;
      }
    }
    canvas.drawRawPoints(
      ui.PointMode.points,
      pts,
      Paint()
        ..color = Tx.alpha(TxDark.text, .07)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_DotGrid old) => false;
}

/// Entrada escalonada de un elemento de la escena.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.animation, required this.still, required this.child, this.from = 0, this.span = .45});

  final Animation<double> animation;
  final bool still;
  final Widget child;
  final double from;
  final double span;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, c) {
          if (still) return Opacity(opacity: animation.value, child: c);
          final v = Curves.easeOutCubic.transform(((animation.value - from) / span).clamp(0.0, 1.0));
          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 22 * (1 - v)), child: c));
        },
      );
}

/// Título que entra palabra por palabra, como en el roadmap.
class _Words extends StatelessWidget {
  const _Words(this.text, {required this.style, required this.animation, required this.still, this.from = .05, this.span = .5, this.gradient});

  final String text;
  final TextStyle style;
  final Animation<double> animation;
  final bool still;
  final double from;
  final double span;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final words = text.split(' ');
    final step = words.length > 1 ? span * .5 / (words.length - 1) : 0.0;
    Widget body = Wrap(
      alignment: WrapAlignment.center,
      spacing: (style.fontSize ?? 30) * .26,
      children: [
        for (var i = 0; i < words.length; i++)
          AnimatedBuilder(
            animation: animation,
            child: Text(words[i], style: style),
            builder: (_, c) {
              if (still) return Opacity(opacity: animation.value, child: c);
              final v = Curves.easeOutCubic.transform(((animation.value - from - step * i) / (span * .5)).clamp(0.0, 1.0));
              return Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, (style.fontSize ?? 30) * .5 * (1 - v)),
                  child: Transform.rotate(angle: .05 * (1 - v), child: c),
                ),
              );
            },
          ),
      ],
    );
    final g = gradient;
    if (g != null) {
      body = ShaderMask(blendMode: BlendMode.srcIn, shaderCallback: (r) => g.createShader(Offset.zero & r.size), child: body);
    }
    return Semantics(label: text, header: true, excludeSemantics: true, child: body);
  }
}

/// Etiqueta inclinada «UNIVERSE 6.0».
class _Sticker extends StatelessWidget {
  const _Sticker({required this.size, required this.animation, required this.still, this.from = .25});

  final double size;
  final Animation<double> animation;
  final bool still;
  final double from;

  @override
  Widget build(BuildContext context) {
    final b = Tx.brandColors;
    final chip = Container(
      padding: EdgeInsets.fromLTRB(size * .28, size * .06, size * .28, size * .1),
      decoration: BoxDecoration(
        gradient: Tx.brand,
        borderRadius: BorderRadius.circular(size * .22),
        boxShadow: [
          BoxShadow(color: Color.lerp(b.strong, Colors.black, .25)!, offset: Offset(0, size * .09)),
          BoxShadow(color: Tx.alpha(b.core, .38), blurRadius: 22, offset: const Offset(0, 8)),
        ],
      ),
      child: Text('UNIVERSE 6.0', maxLines: 1, style: TxDark.display(size, color: Colors.white, height: 1.1)),
    );
    return AnimatedBuilder(
      animation: animation,
      child: chip,
      builder: (_, c) {
        if (still) return Opacity(opacity: animation.value, child: Transform.rotate(angle: -.045, child: c));
        final t = ((animation.value - from) / .5).clamp(0.0, 1.0);
        final v = Curves.easeOutBack.transform(t);
        return Opacity(
          opacity: (t * 2.5).clamp(0.0, 1.0),
          child: Transform.rotate(angle: -.045 - .2 * (1 - v), child: Transform.scale(scale: .4 + .6 * v, child: c)),
        );
      },
    );
  }
}

class _SceneView extends StatelessWidget {
  const _SceneView({required this.scene, required this.animation, required this.still, required this.active});

  final _Scene scene;
  final Animation<double> animation;
  final bool still;
  final bool active;

  Widget _kicker() => _Reveal(
        animation: animation,
        still: still,
        child: GradientText(
          tr(scene.kicker).toUpperCase(),
          align: TextAlign.center,
          gradient: scene.live ? Tx.live : _holo(),
          style: TxDark.body(12, weight: FontWeight.w700).copyWith(letterSpacing: 2.4),
        ),
      );

  Widget _text(double from, [double span = .45]) => _Reveal(
        animation: animation,
        still: still,
        from: from,
        span: span,
        child: Text(tr(scene.text), textAlign: TextAlign.center, style: TxDark.body(16, color: TxDark.muted, height: 1.5)),
      );

  Widget _fit(Widget child, {Alignment align = Alignment.topCenter}) => LayoutBuilder(
        builder: (_, box) => SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: align,
            child: SizedBox(width: math.min(box.maxWidth, 480), child: child),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    switch (scene.kind) {
      case _Kind.hello:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: LayoutBuilder(
            builder: (_, box) => Column(children: [
              SizedBox(height: math.max(0, math.min(box.maxHeight * .42 - 70, box.maxHeight - 240))),
              SizedBox(height: 140, width: double.infinity, child: _Hello(still: still, active: active)),
              const SizedBox(height: 18),
              _text(.4),
            ]),
          ),
        );
      case _Kind.brands:
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          child: _fit(
            Column(mainAxisSize: MainAxisSize.min, children: [
              _kicker(),
              const SizedBox(height: 10),
              _Words(tr(scene.title), style: TxDark.display(32, height: 1.1), animation: animation, still: still, from: .02, span: .25),
              const SizedBox(height: 10),
              _text(.12, .2),
              const SizedBox(height: 22),
              for (final (i, b) in const [
                ('universe_ooodaaa', 'OOODAAA'),
                ('universe_studions', 'OOODAAA STUDIONS'),
                ('universe_odads', 'ODA-DS'),
              ].indexed)
                _BrandLogo(asset: b.$1, name: b.$2, animation: animation, still: still, from: .2 + i * .22, side: i.isEven ? -1 : 1),
            ]),
            align: Alignment.center,
          ),
        );
      default:
        break;
    }

    final List<Widget> lines;
    Widget art = const SizedBox.shrink();
    switch (scene.kind) {
      case _Kind.title:
        lines = [
          _kicker(),
          const SizedBox(height: 12),
          _Words('TREVIX', style: TxDark.display(54, height: 1).copyWith(letterSpacing: 4), animation: animation, still: still),
          const SizedBox(height: 14),
          _Sticker(size: 34, animation: animation, still: still),
          const SizedBox(height: 22),
          _text(.5),
        ];
      case _Kind.farewell:
        art = _Farewell(animation: animation, still: still);
        lines = [
          _kicker(),
          const SizedBox(height: 12),
          _Words(tr(scene.title), style: TxDark.display(38, height: 1.1), animation: animation, still: still, from: .05, span: .2),
          const SizedBox(height: 14),
          _text(.15, .15),
        ];
      case _Kind.close:
        lines = [
          _Sticker(size: 18, animation: animation, still: still, from: 0),
          const SizedBox(height: 18),
          _Words(tr(scene.title), style: TxDark.display(38, height: 1.1), animation: animation, still: still, gradient: _holo()),
          const SizedBox(height: 14),
          _text(.4),
        ];
      default:
        lines = [
          _kicker(),
          const SizedBox(height: 12),
          _Words(tr(scene.title), style: TxDark.display(32, height: 1.1), animation: animation, still: still),
          const SizedBox(height: 14),
          _text(.35),
        ];
    }
    return Column(children: [
      Expanded(flex: (_artShare * 100).round(), child: Center(child: art)),
      Expanded(
        flex: 100 - (_artShare * 100).round(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 8),
          child: _fit(Column(mainAxisSize: MainAxisSize.min, children: lines)),
        ),
      ),
    ]);
  }
}

/// «Hola» en varios idiomas que se escribe con un trazo y cambia en bucle.
class _Hello extends StatefulWidget {
  const _Hello({required this.still, required this.active});

  final bool still;
  final bool active;

  @override
  State<_Hello> createState() => _HelloState();
}

class _HelloState extends State<_Hello> with SingleTickerProviderStateMixin {
  static const _all = ['Hola', 'Hello', 'Olá', 'Bonjour', 'Ciao', 'Hallo', 'こんにちは', '안녕하세요', '你好', 'Привет', 'Merhaba', 'Hej', 'Γεια σου', 'Namaste'];

  late final List<String> _words = () {
    final first = switch (Lang.instance.code) { 'en' => 'Hello', 'pt' => 'Olá', _ => 'Hola' };
    return [first, ..._all.where((w) => w != first)];
  }();
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _i = (_i + 1) % _words.length);
        _c.forward(from: 0);
      }
    });
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Hello old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active) {
      _c.forward(from: 0);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: _words[_i],
        child: RepaintBoundary(child: CustomPaint(painter: _HelloPainter(_words[_i], _c, widget.still))),
      );
}

class _HelloPainter extends CustomPainter {
  _HelloPainter(this.word, this.t, this.still) : super(repaint: t);

  final String word;
  final Animation<double> t;
  final bool still;

  TextPainter _layout(TextStyle style) => TextPainter(text: TextSpan(text: word, style: style), textDirection: TextDirection.ltr, maxLines: 1)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final base = TxDark.display(72, weight: FontWeight.w600, height: 1.2);
    var probe = _layout(base);
    final scale = math.min(1.0, (size.width - 16) / probe.width);
    final style = scale < 1 ? base.copyWith(fontSize: 72 * scale) : base;
    if (scale < 1) {
      probe.dispose();
      probe = _layout(style);
    }
    final origin = Offset((size.width - probe.width) / 2, (size.height - probe.height) / 2);
    final rect = (origin & probe.size).inflate(8);
    final shader = _holo().createShader(rect);
    final fill = _layout(style.copyWith(foreground: Paint()..shader = shader));
    final out = Curves.easeIn.transform(((v - .84) / .16).clamp(0.0, 1.0));

    if (still) {
      final a = math.min(1.0, v / .15) * (1 - out);
      canvas.saveLayer(rect, Paint()..color = Tx.alpha(Colors.white, a));
      fill.paint(canvas, origin);
      canvas.restore();
      probe.dispose();
      fill.dispose();
      return;
    }

    final write = Curves.easeInOutSine.transform((v / .5).clamp(0.0, 1.0));
    final ink = Curves.easeInOutSine.transform(((v - .12) / .5).clamp(0.0, 1.0));
    final stroke = _layout(style.copyWith(
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..shader = shader,
    ));

    canvas.saveLayer(rect.inflate(20), Paint()..color = Tx.alpha(Colors.white, 1 - out));
    canvas.translate(0, -10 * out);
    _wipe(canvas, rect, write, () => stroke.paint(canvas, origin));
    _wipe(canvas, rect, ink, () => fill.paint(canvas, origin));
    if (write > 0 && write < 1) {
      // Punta luminosa que acompaña el trazo.
      final x = rect.left + rect.width * write;
      final y = rect.center.dy + math.sin(write * 26) * rect.height * .16;
      final tip = Offset(x, y);
      canvas.drawCircle(
        tip,
        16,
        Paint()..shader = RadialGradient(colors: [Tx.alpha(Colors.white, .7), Tx.alpha(Tx.brandColors.tertiary, 0)]).createShader(Rect.fromCircle(center: tip, radius: 16)),
      );
    }
    canvas.restore();
    probe.dispose();
    fill.dispose();
    stroke.dispose();
  }

  void _wipe(Canvas canvas, Rect rect, double p, VoidCallback draw) {
    if (p <= 0) return;
    if (p >= 1) return draw();
    canvas.saveLayer(rect, Paint());
    draw();
    final edge = p * 1.2;
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          begin: const Alignment(-1, -.4),
          end: const Alignment(1, .4),
          colors: const [Colors.white, Colors.white, Colors.transparent],
          stops: [0, (edge - .2).clamp(0.0, 1.0), edge.clamp(0.0, 1.0)],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HelloPainter old) => old.word != word || old.still != still;
}

/// Icono de OND-S que se despide y se disuelve en partículas.
class _Farewell extends StatelessWidget {
  const _Farewell({required this.animation, required this.still});

  final Animation<double> animation;
  final bool still;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final s = math.min(150.0, box.maxHeight * .62);
        final icon = Image.asset('assets/icon/universe_onds.png', width: s, height: s, semanticLabel: 'OND-S');
        return AnimatedBuilder(
          animation: animation,
          child: icon,
          builder: (_, child) {
            final v = animation.value;
            if (still) return Opacity(opacity: v * .8, child: child);
            final enter = Curves.easeOutBack.transform((v / .14).clamp(0.0, 1.0));
            final wave = ((v - .16) / .3).clamp(0.0, 1.0);
            final melt = ((v - .5) / .5).clamp(0.0, 1.0);
            Widget face = child!;
            if (melt > 0) {
              final edge = melt * 1.4;
              face = ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: const [Colors.transparent, Colors.white],
                  stops: [(edge - .4).clamp(0.0, 1.0), edge.clamp(0.0, 1.0)],
                ).createShader(r),
                child: face,
              );
            }
            return SizedBox(
              width: s * 1.8,
              height: s * 1.5,
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                Opacity(
                  opacity: (v / .1).clamp(0.0, 1.0),
                  child: Transform.rotate(
                    angle: math.sin(wave * math.pi * 4) * .14 * (1 - wave * .5),
                    alignment: Alignment.bottomCenter,
                    child: Transform.scale(scale: .6 + .4 * enter, child: face),
                  ),
                ),
                if (melt > 0 && melt < 1) Positioned.fill(child: CustomPaint(painter: _DissolvePainter(melt, s))),
              ]),
            );
          },
        );
      });
}

class _DissolvePainter extends CustomPainter {
  _DissolvePainter(this.t, this.side);

  final double t;
  final double side;

  static final _seeds = () {
    final r = math.Random(21);
    return [for (var i = 0; i < 260; i++) (r.nextDouble(), r.nextDouble(), r.nextDouble())];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero) - Offset(side / 2, side / 2);
    final b = Tx.brandColors;
    final paint = Paint();
    for (final (x, y, r) in _seeds) {
      final start = (x + y) / 2 / 1.4 + .1;
      final l = ((t - start) / .35).clamp(0.0, 1.0);
      if (l <= 0 || l >= 1) continue;
      final e = Curves.easeOut.transform(l);
      final p = o + Offset(x * side, y * side) + Offset((r - .3) * 90 * e, -(40 + 90 * r) * e);
      paint.color = Tx.alpha(Color.lerp(b.soft, b.tertiary, r)!, 1 - l);
      canvas.drawCircle(p, 1.2 + r * 1.6, paint);
    }
  }

  @override
  bool shouldRepaint(_DissolvePainter old) => old.t != t;
}

class _BrandLogo extends StatelessWidget {
  const _BrandLogo({required this.asset, required this.name, required this.animation, required this.still, required this.from, required this.side});

  final String asset;
  final String name;
  final Animation<double> animation;
  final bool still;
  final double from;
  final double side;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: AnimatedBuilder(
          animation: animation,
          child: Image.asset('assets/icon/$asset.png', width: 300, semanticLabel: name, filterQuality: FilterQuality.medium),
          builder: (_, c) {
            if (still) return Opacity(opacity: animation.value, child: c);
            final t = ((animation.value - from) / .3).clamp(0.0, 1.0);
            final v = Curves.easeOutBack.transform(t);
            return Opacity(
              opacity: Curves.easeOut.transform(t),
              child: Transform.translate(offset: Offset(side * 60 * (1 - v), 0), child: Transform.scale(scale: .85 + .15 * v, child: c)),
            );
          },
        ),
      );
}
