import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/appearance.dart';
import '../../core/audio.dart';
import '../../core/brand_theme.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/logo.dart';
import 'universe_backdrop.dart';
import 'universe_glass_demo.dart';
import 'universe_particles.dart';

/// Bienvenida a UNIVERSE 6.0 para quien ya tenía TREVIX instalado.
class UniverseWelcomeScreen extends StatefulWidget {
  const UniverseWelcomeScreen({super.key, this.initialPage = 0, this.music = true});

  final int initialPage;
  final bool music;

  static int get pageCount => _scenes.length;
  static int get glassPage => _glassIndex;

  static Iterable<String> get copy => [
        for (final s in _scenes) ...[s.kicker, if (s.kind != _Kind.title) s.title, s.text],
      ].where((t) => t.isNotEmpty);

  @override
  State<UniverseWelcomeScreen> createState() => _UniverseWelcomeScreenState();
}

enum _Kind { hello, title, glass, feature, farewell, brands, close }

class _Scene {
  const _Scene(this.kind, this.shape, this.title, this.text, {this.kicker = '', this.theme = BrandTheme.trevix, this.move = UniverseMove.swirl, this.live = false});

  final _Kind kind;
  final UniverseShape shape;
  final String title;
  final String text;
  final String kicker;
  final BrandTheme theme;
  final UniverseMove move;
  final bool live;

  UniverseTone get tone {
    if (live) return UniverseTone.live;
    if (kind == _Kind.farewell) return UniverseTone.dim;
    // Las escenas de marca respetan el acento que eligió la persona.
    if (theme == BrandTheme.trevix) return UniverseTone.of(Tx.brandColors);
    return _tones[theme]!;
  }
}

final _tones = {for (final t in BrandTheme.values) t: UniverseTone.of(t.colors)};

const _scenes = [
  _Scene(_Kind.hello, UniverseShape.planet, '', 'Qué bueno verte de nuevo.'),
  _Scene(_Kind.title, UniverseShape.planet, 'TREVIX', 'Tu universo acaba de crecer. Te mostramos lo nuevo.', kicker: 'Te damos la bienvenida a', move: UniverseMove.burst),
  _Scene(_Kind.glass, UniverseShape.glass, 'Estilo Liquid Glass',
      'Barras, botones y menús de cristal con animaciones más suaves.',
      kicker: 'Diseño', theme: BrandTheme.ocean, move: UniverseMove.wave),
  _Scene(_Kind.feature, UniverseShape.feed, 'Un feed mejorado',
      'Carga más rápido, gasta menos datos y oculta las barras al bajar. Para ti aprende mejor lo que te gusta.',
      kicker: 'Inicio', move: UniverseMove.sweep),
  _Scene(_Kind.feature, UniverseShape.palette, '15 temas y estilos de grupos',
      'Personaliza tus grupos con nuevos temas, fondos 3D que se mueven al inclinar el teléfono y estilos de burbujas.',
      kicker: 'Grupos', theme: BrandTheme.sunset, move: UniverseMove.burst),
  _Scene(_Kind.feature, UniverseShape.channels, 'Mejoras en los canales de TREVIX',
      'Invita a tus comunidades, usa GIF de perfil y portada, solicita la verificación y silencia las que quieras.',
      kicker: 'Comunidades', theme: BrandTheme.forest, move: UniverseMove.wave),
  _Scene(_Kind.feature, UniverseShape.live, 'Mejoras en los Lives',
      'Audio por el altavoz, giro de cámara durante el directo y notificaciones que te llevan al live activo.',
      kicker: 'En vivo', live: true, move: UniverseMove.burst),
  _Scene(_Kind.feature, UniverseShape.blur, 'Posts con desenfoque',
      'Oculta el texto y la imagen bajo partículas en movimiento. Un toque las dispersa y revela el contenido.',
      kicker: 'Publicaciones'),
  _Scene(_Kind.feature, UniverseShape.clock, 'Publicaciones temporales',
      'Comparte notas de 24 horas con el tiempo restante a la vista. Las respuestas solo las ves tú.',
      kicker: 'Publicaciones', theme: BrandTheme.ember, move: UniverseMove.sweep),
  _Scene(_Kind.feature, UniverseShape.spark, 'Mejoras en IX, la IA de TREVIX',
      'Un chat renovado con accesos rápidos para resolver tus dudas, ayudarte a crear y traducir lo que lees.',
      kicker: 'Inteligencia artificial', move: UniverseMove.burst),
  _Scene(_Kind.feature, UniverseShape.play, 'Fluidez en Reels y videos en grupos',
      'Los Reels cargan por adelantado. En los grupos, los videos se reproducen en la conversación y puedes editarlos después de enviarlos.',
      kicker: 'Video', theme: BrandTheme.sunset, move: UniverseMove.sweep),
  _Scene(_Kind.feature, UniverseShape.chat, 'Traductor de mensajes en tiempo real',
      'Cada persona escribe en su idioma y tú lees los mensajes en el tuyo, al instante, en chats y grupos.',
      kicker: 'Mensajes', theme: BrandTheme.ocean, move: UniverseMove.wave),
  _Scene(_Kind.feature, UniverseShape.shield, 'Bloqueador de spam y respuestas automáticas',
      'El spam va a su propia carpeta y tus mensajes de bienvenida y ausencia responden por ti.',
      kicker: 'Mensajes', theme: BrandTheme.forest),
  _Scene(_Kind.farewell, UniverseShape.waves, 'Adiós, OND-S',
      'Gracias por acompañarnos en este camino. Hoy empieza una nueva etapa.',
      kicker: 'Despedida', move: UniverseMove.wave),
  _Scene(_Kind.brands, UniverseShape.rings, 'Bienvenidos a casa',
      'La familia detrás de TREVIX se reúne bajo un mismo nombre.',
      kicker: 'Nueva etapa', theme: BrandTheme.ocean, move: UniverseMove.burst),
  _Scene(_Kind.close, UniverseShape.hash, 'Tu universo te espera', 'Conecta. Comparte. Descubre.', move: UniverseMove.burst),
];

final int _glassIndex = _scenes.indexWhere((s) => s.kind == _Kind.glass);

const _headerHeight = 56.0;
const _footerHeight = 128.0;
const _artShare = .5;
const _glassArtShare = .46;
const _musicKey = 'universe';
const _musicAsset = 'assets/audio/universe.m4a';
const _spring = LiquidSpringCurve();

class _UniverseWelcomeScreenState extends State<UniverseWelcomeScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final PageController _page = PageController(initialPage: widget.initialPage);
  late final ValueNotifier<double> _progress = ValueNotifier(widget.initialPage.toDouble());
  final ValueNotifier<double> _time = ValueNotifier(0);
  final ValueNotifier<double> _beat = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_tick);
  late final AnimationController _scene = AnimationController(vsync: this, duration: _durationFor(widget.initialPage));
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final AnimationController _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late int _index = widget.initialPage;
  bool _still = false;
  bool _started = false;
  bool _leaving = false;
  bool _muted = false;
  bool _fadingOut = false;
  double _volume = 0;
  Timer? _warm;
  Timer? _fade;
  late bool _glass;
  late bool _sawGlass = widget.initialPage >= _glassIndex;
  List<UniverseFigure> _figures = const [];
  Size? _figureSize;
  EdgeInsets? _figurePad;

  static Duration _durationFor(int i) => switch (_scenes[i].kind) {
        _Kind.farewell => const Duration(milliseconds: 4600),
        _Kind.brands => const Duration(milliseconds: 3200),
        _ => const Duration(milliseconds: 1500),
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _glass = context.read<AppState>().universeReplay ? Appearance.instance.liquidGlass : true;
    _page.addListener(() => _progress.value = _page.page ?? _index.toDouble());
    var next = 0;
    _warm = Timer.periodic(const Duration(milliseconds: 120), (t) {
      if (next >= _scenes.length) return t.cancel();
      UniverseParticles.warm(_scenes[next++].shape);
    });
    if (widget.music) _startMusic();
  }

  void _tick(Duration d) {
    final t = d.inMicroseconds / 1e6;
    var clock = t;
    if (widget.music && !_muted && songPlayer.isPlaying(_musicKey)) {
      clock = songPlayer.positionNow.inMicroseconds / 1e6;
    }
    _beat.value = _muted ? 0 : universePulse(clock);
    _time.value = t;
  }

  Future<void> _startMusic() async {
    await songPlayer.playAsset(_musicKey, _musicAsset, loop: true, volume: 0);
    if (!mounted || _leaving) {
      songPlayer.stop(_musicKey);
      return;
    }
    if (_muted) {
      songPlayer.pause();
      return;
    }
    _fadeTo(1, 1800);
  }

  void _fadeTo(double target, int ms, [VoidCallback? done]) {
    _fade?.cancel();
    final from = _volume;
    final steps = math.max(1, ms ~/ 60);
    var i = 0;
    _fade = Timer.periodic(const Duration(milliseconds: 60), (t) {
      i++;
      _volume = from + (target - from) * (i / steps);
      if (songPlayer.currentKey == _musicKey) songPlayer.setVolume(_volume);
      if (i >= steps) {
        t.cancel();
        done?.call();
      }
    });
  }

  void _fadeOutMusic() {
    if (!widget.music || _fadingOut) return;
    _fadingOut = true;
    if (_muted || songPlayer.currentKey != _musicKey) {
      _fade?.cancel();
      songPlayer.stop(_musicKey);
      return;
    }
    _fadeTo(0, 900, () => songPlayer.stop(_musicKey));
  }

  void _toggleMusic() {
    HapticFeedback.selectionClick();
    setState(() => _muted = !_muted);
    if (!widget.music) return;
    if (_muted) {
      _fade?.cancel();
      songPlayer.pause();
    } else if (songPlayer.currentKey == _musicKey) {
      songPlayer.resume(_musicKey);
      _fadeTo(1, 600);
    } else {
      _startMusic();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.music || _leaving) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      songPlayer.pause();
    } else if (state == AppLifecycleState.resumed && !_muted) {
      songPlayer.resume(_musicKey);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Appearance.motionReduced(context);
    if (_still) {
      _ticker.stop();
      _beat.value = 0;
      _open.value = 1;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    if (!_started) {
      _started = true;
      if (!_still) _open.forward();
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
    WidgetsBinding.instance.removeObserver(this);
    // El fundido de salida sigue sonando aunque la pantalla ya se haya cerrado.
    if (widget.music && !_fadingOut) {
      _fade?.cancel();
      songPlayer.stop(_musicKey);
    }
    _warm?.cancel();
    _ticker.dispose();
    _page.dispose();
    _scene.dispose();
    _open.dispose();
    _exit.dispose();
    _progress.dispose();
    _time.dispose();
    _beat.dispose();
    super.dispose();
  }

  void _onPage(int i) {
    HapticFeedback.selectionClick();
    if (i >= _glassIndex) _sawGlass = true;
    if (i > _glassIndex) _saveGlass();
    setState(() => _index = i);
    _play();
  }

  void _saveGlass() {
    if (!_sawGlass) return;
    final a = Appearance.instance;
    if (a.liquidGlass != _glass) a.setLiquidGlass(_glass);
  }

  void _next() {
    if (_leaving) return;
    if (_index >= _scenes.length - 1) {
      _finish(cinematic: true);
    } else if (_still) {
      _page.jumpToPage(_index + 1);
    } else {
      _page.animateToPage(_index + 1, duration: const Duration(milliseconds: 900), curve: Curves.easeInOutCubic);
    }
  }

  Future<void> _finish({bool cinematic = false}) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    HapticFeedback.mediumImpact();
    final state = context.read<AppState>();
    _saveGlass();
    _fadeOutMusic();
    if (cinematic && !_still) {
      await _exit.forward();
      if (!mounted) return;
    }
    state.finishUniverseWelcome();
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
    final fit = math.min(size.width * .35, art * .45) / short;
    return _figures = [
      for (final s in _scenes)
        switch (s.kind) {
          _Kind.hello => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: Offset(.5, (top + body * .42) / size.height), scale: math.min(size.width * .62, body * .5) / short, opacity: .3),
          _Kind.title => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: artCenter, scale: math.min(size.width * .44, art * .62) / short),
          _Kind.glass => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: Offset(.5, (top + body * _glassArtShare / 2) / size.height), scale: fit * 1.3, opacity: .35),
          _Kind.farewell => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: artCenter, scale: fit * .8, opacity: .5),
          _Kind.brands => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: Offset(.5, (top + body * .62) / size.height), scale: size.width * .5 / short, opacity: .2),
          _Kind.close => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: artCenter, scale: fit * .9),
          _Kind.feature => UniverseFigure(s.shape, tone: s.tone, move: s.move, center: artCenter, scale: fit),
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
          backgroundColor: Colors.black,
          body: LayoutBuilder(builder: (context, box) {
            final figures = _layout(box.biggest, pad);
            return Stack(children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_open, _exit]),
                  builder: (_, c) {
                    final o = Curves.easeOutCubic.transform(_open.value);
                    final x = Curves.easeInCubic.transform(_exit.value);
                    return Opacity(
                      opacity: Curves.easeOut.transform((_open.value * 1.6).clamp(0.0, 1.0)),
                      child: Transform.scale(scale: .72 + .28 * o + .6 * x, alignment: const Alignment(0, -.3), child: c),
                    );
                  },
                  child: Stack(fit: StackFit.expand, children: [
                    const ColoredBox(color: TxDark.bg),
                    UniverseBackdrop(figures: figures, progress: _progress, time: _time, beat: _beat, still: _still),
                    UniverseParticles(figures: figures, progress: _progress, time: _time, beat: _beat, still: _still),
                  ]),
                ),
              ),
              const Positioned.fill(child: UniverseVignette()),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_open, _exit]),
                  builder: (_, c) => Opacity(
                    opacity: (Curves.easeOut.transform(((_open.value - .25) / .5).clamp(0.0, 1.0)) * (1 - _exit.value * 1.6)).clamp(0.0, 1.0),
                    child: c,
                  ),
                  child: IgnorePointer(
                    ignoring: _leaving,
                    child: SafeArea(child: _content(last, figures)),
                  ),
                ),
              ),
              if (!_still) Positioned.fill(child: IgnorePointer(child: _Lens(progress: _progress))),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _ExitPainter(_exit, _scenes.last.tone)))),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _content(bool last, List<UniverseFigure> figures) => Column(children: [
        SizedBox(
          height: _headerHeight,
          child: Row(children: [
            const SizedBox(width: 22),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 260),
                  opacity: _index == 0 ? 0 : 1,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const TrevixLogo(size: 26),
                      const SizedBox(width: 9),
                      Text('TREVIX', style: TxDark.display(17).copyWith(letterSpacing: 1.6)),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _GlassButton(
              label: _muted ? tr('Activar música') : tr('Silenciar música'),
              onTap: _toggleMusic,
              padding: const EdgeInsets.all(9),
              child: Icon(_muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_2_fill, size: 17, color: TxDark.text),
            ),
            const SizedBox(width: 8),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: last ? 0 : 1,
              child: IgnorePointer(
                ignoring: last,
                child: _GlassButton(onTap: _finish, child: Text(tr('Omitir'), style: TxDark.body(14, weight: FontWeight.w600))),
              ),
            ),
            const SizedBox(width: 14),
          ]),
        ),
        Expanded(
          child: PageView.builder(
            controller: _page,
            itemCount: _scenes.length,
            physics: const ClampingScrollPhysics(),
            onPageChanged: _onPage,
            itemBuilder: (_, i) => _PageFrame(
              index: i,
              progress: _progress,
              still: _still,
              child: _SceneView(
                scene: _scenes[i],
                index: i,
                progress: _progress,
                time: _time,
                animation: i == _index ? _scene : kAlwaysCompleteAnimation,
                still: _still,
                active: i == _index,
                glass: _glass,
                onGlass: (v) => setState(() => _glass = v),
              ),
            ),
          ),
        ),
        SizedBox(
          height: _footerHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  _ProgressBar(progress: _progress, index: _index, figures: figures),
                  const SizedBox(height: 12),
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
      ]);
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.child, required this.onTap, this.label, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8)});

  final Widget child;
  final VoidCallback onTap;
  final String? label;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: LiquidGlassPress(
            child: LiquidGlassPane(
              dark: true,
              borderRadius: BorderRadius.circular(18),
              fill: Tx.alpha(TxDark.surface1, .35),
              padding: padding,
              child: child,
            ),
          ),
        ),
      );
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress, required this.index, required this.figures});

  final ValueNotifier<double> progress;
  final int index;
  final List<UniverseFigure> figures;

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    return LiquidGlassPane(
      dark: true,
      borderRadius: BorderRadius.circular(16),
      fill: Tx.alpha(TxDark.surface1, .3),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(children: [
        Text(two(index + 1), style: TxDark.display(13)),
        Text(' / ${two(_scenes.length)}', style: TxDark.display(13, weight: FontWeight.w500, color: TxDark.muted)),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            height: 4,
            decoration: BoxDecoration(color: Tx.alpha(Colors.white, .12), borderRadius: BorderRadius.circular(2)),
            alignment: Alignment.centerLeft,
            child: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (_, p, __) => FractionallySizedBox(
                widthFactor: ((p + 1) / _scenes.length).clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: UniverseTone.at(figures, p).gradient, borderRadius: BorderRadius.circular(2)),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Profundidad y desenfoque al cambiar de escena; con «Reducir movimiento» solo se funde.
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
          if (still) {
            return Opacity(opacity: 1 - d.abs(), child: Transform.translate(offset: Offset(-d * w, 0), child: child));
          }
          final k = d.abs();
          Widget out = Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .001)
              ..translateByDouble(-d * w * .55, 0, 0, 1)
              ..rotateY(-d * .35)
              ..scaleByDouble(1 - .14 * k, 1 - .14 * k, 1, 1),
            child: child,
          );
          if (k > .02) out = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 8 * k, sigmaY: 8 * k), child: out);
          return Opacity(opacity: (1 - k * 1.25).clamp(0.0, 1.0), child: out);
        },
      );
}

/// Capa que se desplaza a su propio ritmo durante el cambio de escena.
class _Parallax extends StatelessWidget {
  const _Parallax({required this.index, required this.progress, required this.still, required this.amount, required this.child});

  final int index;
  final ValueNotifier<double> progress;
  final bool still;
  final double amount;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (still) return child;
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      child: child,
      builder: (_, p, c) => Transform.translate(offset: Offset((index - p).clamp(-1.0, 1.0) * amount, 0), child: c),
    );
  }
}

/// Lente de vidrio que cruza la pantalla en los cambios principales.
class _Lens extends StatelessWidget {
  const _Lens({required this.progress});

  final ValueNotifier<double> progress;

  static bool _major(int i) {
    if (i < 0 || i + 1 >= _scenes.length) return false;
    final a = _scenes[i].kind, b = _scenes[i + 1].kind;
    return a != _Kind.feature || b != _Kind.feature;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, p, __) {
            final i = p.floor();
            final m = p - i;
            if (m <= .01 || m >= .99 || !_major(i)) return const SizedBox.shrink();
            final w = box.maxWidth, h = box.maxHeight;
            final d = math.min(h * .42, w * .9);
            final x = w + d * .2 - (w + d * .4) * Curves.easeInOutSine.transform(m);
            final swell = math.sin(m * math.pi);
            return Stack(children: [
              Positioned(
                left: x - d / 2,
                top: h * .45 - d / 2,
                width: d,
                height: d,
                child: Opacity(
                  opacity: (swell * .8).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scaleX: .6 + .3 * swell,
                    child: LiquidGlassPane(
                      dark: true,
                      sigma: 6,
                      borderRadius: BorderRadius.circular(d / 2),
                      fill: Tx.alpha(_scenes[i + 1].tone.stops[0], .06),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      );
}

/// Expansión de luz al entrar a TREVIX.
class _ExitPainter extends CustomPainter {
  _ExitPainter(this.t, this.tone) : super(repaint: t);

  final Animation<double> t;
  final UniverseTone tone;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v <= 0) return;
    final e = Curves.easeInOutCubic.transform(v);
    final c = Offset(size.width / 2, size.height * .35);
    final r = size.longestSide * (0.05 + 1.3 * e);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [Tx.alpha(Colors.white, .9 * e), Tx.alpha(tone.stops[1], .85 * e), Tx.alpha(tone.deep[0], .7 * e), Tx.alpha(tone.deep[1], 0)],
          stops: const [0, .3, .7, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_ExitPainter old) => false;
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
          final t = ((animation.value - from) / span).clamp(0.0, 1.0);
          final v = _spring.transform(t);
          return Opacity(
            opacity: Curves.easeOut.transform(t),
            child: Transform.translate(offset: Offset(0, 26 * (1 - v)), child: Transform.scale(scale: .96 + .04 * v, child: c)),
          );
        },
      );
}

/// Título que entra palabra por palabra, con brillo holográfico.
class _Words extends StatelessWidget {
  const _Words(this.text, {required this.style, required this.animation, required this.still, required this.tone, required this.time, this.from = .05, this.span = .5, this.full = false});

  final String text;
  final TextStyle style;
  final Animation<double> animation;
  final bool still;
  final UniverseTone tone;
  final ValueListenable<double> time;
  final double from;
  final double span;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final words = text.split(' ');
    final size = style.fontSize ?? 30;
    final step = words.length > 1 ? span * .45 / (words.length - 1) : 0.0;
    final body = Wrap(
      alignment: WrapAlignment.center,
      spacing: size * .26,
      children: [
        for (var i = 0; i < words.length; i++)
          AnimatedBuilder(
            animation: animation,
            child: Text(words[i], style: style),
            builder: (_, c) {
              if (still) return Opacity(opacity: animation.value, child: c);
              final t = ((animation.value - from - step * i) / (span * .55)).clamp(0.0, 1.0);
              final v = _spring.transform(t);
              return Opacity(
                opacity: Curves.easeOut.transform((t * 1.6).clamp(0.0, 1.0)),
                child: Transform.translate(
                  offset: Offset(0, size * .6 * (1 - v)),
                  child: Transform.rotate(angle: .06 * (1 - v), child: Transform.scale(scale: .85 + .15 * v, child: c)),
                ),
              );
            },
          ),
      ],
    );
    final base = full ? tone.stops[0] : TxDark.text;
    final shine = full ? tone.stops[3] : tone.stops[0];
    final glint = full ? tone.stops[2] : (identical(tone, UniverseTone.dim) ? TxDark.muted : tone.stops[3]);
    return Semantics(
      label: text,
      header: true,
      excludeSemantics: true,
      child: ValueListenableBuilder<double>(
        valueListenable: time,
        child: body,
        builder: (_, t, c) {
          final shift = still ? .5 : (t * .22) % 1;
          final x = -1.6 + shift * 3.2;
          return ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => LinearGradient(
              begin: Alignment(x - 1, -.5),
              end: Alignment(x + 1, .5),
              colors: [base, shine, glint, base],
              stops: const [0, .4, .6, 1],
            ).createShader(Offset.zero & r.size),
            child: c,
          );
        },
      ),
    );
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
        final v = _spring.transform(t);
        return Opacity(
          opacity: (t * 2.5).clamp(0.0, 1.0),
          child: Transform.rotate(angle: -.045 - .2 * (1 - v), child: Transform.scale(scale: .4 + .6 * v, child: c)),
        );
      },
    );
  }
}

class _SceneView extends StatelessWidget {
  const _SceneView({
    required this.scene,
    required this.index,
    required this.progress,
    required this.time,
    required this.animation,
    required this.still,
    required this.active,
    required this.glass,
    required this.onGlass,
  });

  final _Scene scene;
  final int index;
  final ValueNotifier<double> progress;
  final ValueListenable<double> time;
  final Animation<double> animation;
  final bool still;
  final bool active;
  final bool glass;
  final ValueChanged<bool> onGlass;

  Widget _layer(double amount, Widget child) => _Parallax(index: index, progress: progress, still: still, amount: amount, child: child);

  Widget _kicker() => _layer(
        40,
        _Reveal(
          animation: animation,
          still: still,
          child: GradientText(
            tr(scene.kicker).toUpperCase(),
            align: TextAlign.center,
            gradient: scene.kind == _Kind.farewell ? const LinearGradient(colors: [TxDark.muted, TxDark.subtle]) : scene.tone.gradient,
            style: TxDark.body(12, weight: FontWeight.w700).copyWith(letterSpacing: 2.4),
          ),
        ),
      );

  Widget _title(double size, {double from = .05, double span = .5, bool full = false, String? text, double spacing = -.4}) => _layer(
        70,
        _Words(
          text ?? tr(scene.title),
          style: TxDark.display(size, height: 1.1).copyWith(letterSpacing: spacing),
          animation: animation,
          still: still,
          tone: scene.tone,
          time: time,
          from: from,
          span: span,
          full: full,
        ),
      );

  Widget _text(double from, [double span = .45]) => _layer(
        110,
        _Reveal(
          animation: animation,
          still: still,
          from: from,
          span: span,
          child: Text(tr(scene.text), textAlign: TextAlign.center, style: TxDark.body(15.5, color: Tx.alpha(TxDark.text, .78), height: 1.45)),
        ),
      );

  Widget _panel(List<Widget> children) => _Reveal(
        animation: animation,
        still: still,
        span: .3,
        child: LiquidGlassPane(
          dark: true,
          borderRadius: BorderRadius.circular(Tx.radiusXl),
          fill: Tx.alpha(TxDark.surface1, .42),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
          child: SizedBox(width: double.infinity, child: Column(mainAxisSize: MainAxisSize.min, children: children)),
        ),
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

  Widget _glassChoice() => _Reveal(
        animation: animation,
        still: still,
        from: .45,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          decoration: BoxDecoration(
            color: Tx.alpha(Colors.white, .07),
            borderRadius: BorderRadius.circular(Tx.radiusLg),
            border: Border.all(color: TxDark.borderStrong),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Usar Liquid Glass'), style: TxDark.body(15, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(tr('Puedes cambiarlo cuando quieras en Apariencia.'), style: TxDark.body(12, color: TxDark.muted)),
              ]),
            ),
            const SizedBox(width: 12),
            Semantics(label: tr('Usar Liquid Glass'), child: TxSwitch(value: glass, onChanged: onGlass)),
          ]),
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
              SizedBox(height: 140, width: double.infinity, child: _Hello(still: still, active: active, tone: scene.tone)),
              const SizedBox(height: 18),
              _text(.4),
            ]),
          ),
        );
      case _Kind.brands:
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: _fit(
            Column(mainAxisSize: MainAxisSize.min, children: [
              _kicker(),
              const SizedBox(height: 10),
              _title(32, from: .02, span: .25),
              const SizedBox(height: 10),
              _text(.12, .2),
              const SizedBox(height: 18),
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

    Widget art = const SizedBox.shrink();
    final Widget body;
    var share = _artShare;
    switch (scene.kind) {
      case _Kind.title:
        body = Column(mainAxisSize: MainAxisSize.min, children: [
          _kicker(),
          const SizedBox(height: 12),
          _title(54, text: 'TREVIX', spacing: 4),
          const SizedBox(height: 14),
          _Sticker(size: 34, animation: animation, still: still),
          const SizedBox(height: 22),
          _text(.5),
        ]);
      case _Kind.glass:
        share = _glassArtShare;
        art = _Reveal(animation: animation, still: still, span: .5, child: UniverseGlassDemo(glass: glass, time: time, still: still));
        body = _panel([
          _kicker(),
          const SizedBox(height: 8),
          _title(28),
          const SizedBox(height: 8),
          _text(.3),
          const SizedBox(height: 14),
          _glassChoice(),
        ]);
      case _Kind.farewell:
        art = _Farewell(animation: animation, still: still);
        body = _panel([_kicker(), const SizedBox(height: 10), _title(36, span: .2), const SizedBox(height: 12), _text(.15, .15)]);
      case _Kind.close:
        body = Column(mainAxisSize: MainAxisSize.min, children: [
          _Sticker(size: 18, animation: animation, still: still, from: 0),
          const SizedBox(height: 18),
          _title(38, full: true),
          const SizedBox(height: 14),
          _text(.4),
        ]);
      default:
        body = _panel([_kicker(), const SizedBox(height: 10), _title(30), const SizedBox(height: 12), _text(.35)]);
    }
    return Column(children: [
      Expanded(flex: (share * 100).round(), child: Center(child: _layer(-60, art))),
      Expanded(
        flex: 100 - (share * 100).round(),
        child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 8), child: _fit(body)),
      ),
    ]);
  }
}

/// «Hola» en varios idiomas que se escribe con un trazo y cambia en bucle.
class _Hello extends StatefulWidget {
  const _Hello({required this.still, required this.active, required this.tone});

  final bool still;
  final bool active;
  final UniverseTone tone;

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
        child: RepaintBoundary(child: CustomPaint(painter: _HelloPainter(_words[_i], _c, widget.still, widget.tone))),
      );
}

class _HelloPainter extends CustomPainter {
  _HelloPainter(this.word, this.t, this.still, this.tone) : super(repaint: t);

  final String word;
  final Animation<double> t;
  final bool still;
  final UniverseTone tone;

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
    final shader = tone.gradient.createShader(rect);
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
  Widget build(BuildContext context) {
    final logo = Image.asset('assets/icon/$asset.png', width: 270, semanticLabel: name, filterQuality: FilterQuality.medium);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: AnimatedBuilder(
        animation: animation,
        child: logo,
        builder: (_, c) {
          final t = still ? 1.0 : ((animation.value - from) / .32).clamp(0.0, 1.0);
          final v = _spring.transform(t);
          final flash = still ? 0.0 : ((animation.value - from - .12) / .22).clamp(0.0, 1.0);
          final panel = LiquidGlassPane(
            dark: true,
            borderRadius: BorderRadius.circular(Tx.radiusLg),
            fill: Tx.alpha(TxDark.surface1, .4),
            child: Stack(alignment: Alignment.center, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), child: c),
              if (flash > 0 && flash < 1)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-2.4 + flash * 3.6, -.4),
                        end: Alignment(-1.2 + flash * 3.6, .4),
                        colors: [Tx.alpha(Colors.white, 0), Tx.alpha(Colors.white, .32), Tx.alpha(Colors.white, 0)],
                      ),
                    ),
                  ),
                ),
            ]),
          );
          if (still) return Opacity(opacity: animation.value, child: panel);
          return Opacity(
            opacity: Curves.easeOut.transform(t),
            child: Transform.translate(offset: Offset(side * 70 * (1 - v), 0), child: Transform.scale(scale: .85 + .15 * v, child: panel)),
          );
        },
      ),
    );
  }
}
