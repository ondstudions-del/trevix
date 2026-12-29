import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/appearance.dart';
import 'core/i18n.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_shell.dart';
import 'screens/intro/intro_screen.dart';
import 'screens/intro/universe_welcome_screen.dart';
import 'screens/livekit/incoming_call_sheet.dart';
import 'screens/settings/app_lock_screen.dart';
import 'widgets/common.dart';
import 'widgets/logo.dart';
import 'widgets/maintenance_banner.dart';
import 'widgets/offline_banner.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// Si algo cierra también la pantalla de inicio (dos «atrás» seguidos al terminar una descarga, un diálogo que se
/// cierra dos veces…), el Navigator quedaría vacío: la app se vería en blanco y Android la mandaría al fondo así.
/// Esto vuelve a poner el inicio.
class _RootGuard extends NavigatorObserver {
  int _routes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _routes++;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _check(-1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _check(-1);

  void _check(int delta) {
    _routes = (_routes + delta).clamp(0, 1 << 20);
    if (_routes > 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_routes > 0) return;
      navigator?.push(MaterialPageRoute<void>(settings: const RouteSettings(name: Navigator.defaultRouteName), builder: (_) => const _Gate()));
    });
  }
}

final _rootGuard = _RootGuard();

class TrevixApp extends StatefulWidget {
  const TrevixApp({super.key});

  @override
  State<TrevixApp> createState() => _TrevixAppState();
}

class _TrevixAppState extends State<TrevixApp> with WidgetsBindingObserver {
  final _appearance = Appearance.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appearance.addListener(_restyle);
    Lang.instance.addListener(_restyle);
  }

  @override
  void dispose() {
    _appearance.removeListener(_restyle);
    Lang.instance.removeListener(_restyle);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() =>
      _appearance.platformChanged(WidgetsBinding.instance.platformDispatcher.platformBrightness);

  @override
  void didChangeLocales(List<Locale>? locales) => Lang.instance.systemChanged();

  /// Los colores de [Tx] y los textos de [tr] no dependen del contexto: al cambiar la paleta o el idioma se
  /// reconstruye todo lo que está montado, sin perder el estado de las pantallas abiertas.
  void _restyle() {
    setState(() {});
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
    SystemChrome.setSystemUIOverlayStyle(Tx.overlay);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Tx.theme(reduceMotion: _appearance.reduceMotion, liquidGlass: _appearance.liquidGlass);
    return MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [_rootGuard],
      title: 'TREVIX',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode: Tx.isDark ? ThemeMode.dark : ThemeMode.light,
      locale: Lang.instance.locale,
      supportedLocales: const [Locale('es'), Locale('en'), Locale('pt')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LiveKitCallListener(
        child: MaintenanceBanner(
          child: OfflineBanner(
            child: MediaQuery(
              data: _appearance.apply(MediaQuery.of(context)),
              child: AnnotatedRegion<SystemUiOverlayStyle>(value: Tx.overlay, child: child ?? const SizedBox.shrink()),
            ),
          ),
        ),
      ),
      home: const _Gate(),
      // Un enlace que abre la app llega como ruta inicial («/post.php?id=5»): lo atiende DeepLinks, no el Navigator.
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(settings: const RouteSettings(name: Navigator.defaultRouteName), builder: (_) => const _Gate()),
      ],
    );
  }
}

/// Arranque → intro (solo la primera vez) → inicio de sesión o la app.
class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  Key? _current;

  /// El logo se dibuja (~1,2 s) y queda 3 s en pantalla antes de entrar; solo en el arranque en frío.
  bool _splashHold = true;
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    _splashTimer = Timer(const Duration(milliseconds: 4200), () {
      if (mounted) setState(() => _splashHold = false);
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final Widget child;
    if (state.boot == BootState.loading || (_splashHold && state.boot == BootState.ready)) {
      child = const _Splash(key: ValueKey('splash'));
    } else if (state.boot == BootState.failed) {
      child = _BootError(key: const ValueKey('error'), message: state.bootError ?? '', onRetry: state.start);
    } else if (!state.introSeen) {
      child = const IntroScreen(key: ValueKey('intro'));
    } else if (state.universePending) {
      child = const UniverseWelcomeScreen(key: ValueKey('universe'));
    } else if (!state.signedIn || state.addingAccount) {
      child = const LoginScreen(key: ValueKey('login'));
    } else {
      child = AppLockGate(key: ValueKey('home-${state.me!.id}'), child: const HomeShell());
    }
    if (_current != null && _current != child.key) {
      // Al entrar o salir de la cuenta se cierran las pantallas abiertas encima (registro, ajustes…).
      WidgetsBinding.instance.addPostFrameCallback((_) => navigatorKey.currentState?.popUntil((r) => r.isFirst));
    }
    _current = child.key;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween(begin: .98, end: 1.0).animate(anim), child: c),
      ),
      child: child,
    );
  }
}

class _Splash extends StatefulWidget {
  const _Splash({super.key});

  @override
  State<_Splash> createState() => _SplashState();
}

class _SplashState extends State<_Splash> with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _wave.stop();
      _wave.value = .5;
    } else if (!_wave.isAnimating) {
      _wave.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final brand = Tx.brandColors;
    final primary = brand.core;
    final secondary = brand.secondary;
    final dotBase = isDark ? Tx.alpha(Tx.text, .09) : Tx.alpha(Tx.text, .08);

    return Scaffold(
      backgroundColor: Tx.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _wave,
            builder: (_, __) => CustomPaint(
              painter: _SplashDotGridPainter(
                progress: Curves.easeInOutSine.transform(_wave.value),
                primary: primary,
                secondary: secondary,
                baseColor: dotBase,
                isDark: isDark,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(),
                const TrevixLogoDraw(size: 96, glow: true, loop: false),
                const SizedBox(height: 24),
                Text(
                  'TREVIX',
                  style: Tx.display(22, weight: FontWeight.w700).copyWith(letterSpacing: 2.4),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'from',
                        style: Tx.body(12.5, color: Tx.muted, weight: FontWeight.w500).copyWith(letterSpacing: .5),
                      ),
                      const SizedBox(height: 4),
                      const OoodaaaLogo(height: 34),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashDotGridPainter extends CustomPainter {
  const _SplashDotGridPainter({
    required this.progress,
    required this.primary,
    required this.secondary,
    required this.baseColor,
    required this.isDark,
  });

  final double progress;
  final Color primary;
  final Color secondary;
  final Color baseColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 22.0;
    final waveX = (-0.2 + progress * 1.4) * size.width;
    final bandWidth = size.width * 0.42;
    final paint = Paint()..style = PaintingStyle.fill;

    // Suave aura del color de marca que acompaña el barrido
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: Alignment(-0.6 + progress * 1.2, -0.15),
        radius: 0.85,
        colors: [
          primary.withValues(alpha: isDark ? 0.16 : 0.12),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final cols = (size.width / spacing).ceil() + 1;
    final rows = (size.height / spacing).ceil() + 1;
    final offsetX = (size.width - (cols - 1) * spacing) / 2;
    final offsetY = (size.height - (rows - 1) * spacing) / 2;

    for (var r = 0; r < rows; r++) {
      final y = offsetY + r * spacing;
      final yn = size.height > 0 ? (y / size.height).clamp(0.0, 1.0) : 0.0;
      // Leve inclinación diagonal para que la onda se sienta orgánica
      final rowShift = (yn - 0.5) * size.width * 0.18;

      for (var c = 0; c < cols; c++) {
        final x = offsetX + c * spacing;
        final dist = ((x + rowShift) - waveX).abs();
        final t = (1.0 - (dist / bandWidth)).clamp(0.0, 1.0);
        final pulse = t * t * (3.0 - 2.0 * t); // smoothstep

        final radius = 1.35 + pulse * 1.85;
        final xn = size.width > 0 ? (x / size.width).clamp(0.0, 1.0) : 0.0;
        final brandTone = Color.lerp(primary, secondary, (xn + yn) * 0.5) ?? primary;
        final activeAlpha = isDark ? (0.14 + pulse * 0.52) : (0.12 + pulse * 0.44);

        paint.color = pulse > 0.01
            ? Color.lerp(baseColor, brandTone.withValues(alpha: activeAlpha), pulse) ?? baseColor
            : baseColor;

        // Sutil respiración vertical al pasar la onda
        final dy = math.sin(pulse * math.pi) * -2.0;
        canvas.drawCircle(Offset(x, y + dy), radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SplashDotGridPainter old) =>
      old.progress != progress ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.isDark != isDark;
}

class _BootError extends StatelessWidget {
  const _BootError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: EmptyState(
            icon: CupertinoIcons.wifi_slash,
            title: tr('No pudimos conectar'),
            message: message,
            action: SizedBox(width: 220, child: GradientButton(label: tr('Reintentar'), icon: CupertinoIcons.refresh, onPressed: onRetry)),
          ),
        ),
      ),
    );
  }
}
