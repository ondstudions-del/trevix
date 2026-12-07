import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/i18n.dart';
import '../../core/pet_game.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';

/// Abre TREVIX DRAGON (minijuego oficial) a pantalla completa.
Future<void> openPetDragonGame(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push(
    CupertinoPageRoute<void>(fullscreenDialog: true, builder: (_) => const PetDragonGameScreen()),
  );
}

enum _Phase { loading, error, menu, playing, paused, results }

class PetDragonGameScreen extends StatefulWidget {
  const PetDragonGameScreen({super.key});

  @override
  State<PetDragonGameScreen> createState() => _PetDragonGameScreenState();
}

class _PetDragonGameScreenState extends State<PetDragonGameScreen> with WidgetsBindingObserver {
  WebViewController? _web;
  _Phase _phase = _Phase.loading;
  double _progress = 0;
  String _status = '';
  String? _error;
  bool _gameReady = false;
  PetGameProfile _profile = const PetGameProfile();
  PetGameProfile? _before;
  PetGameProfile? _after;
  PetGameRun? _lastRun;
  int _lastKills = 0;
  bool _newRecord = false;
  bool _saving = false;
  bool _savedOffline = false;
  bool _insetsSent = false;
  bool _exitAfterSave = false;
  Timer? _exitFallback;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(_boot());
  }

  @override
  void dispose() {
    _exitFallback?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _phase == _Phase.playing) _pause();
  }

  Future<void> _boot() async {
    setState(() {
      _phase = _Phase.loading;
      _progress = 0;
      _error = null;
      _status = tr('Preparando TREVIX DRAGON…');
    });
    try {
      await PetGameStore.installBundle();
      setState(() => _status = tr('Descargando recursos al teléfono…'));
      await PetGameStore.ensureModels(onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      final cached = await PetGameStore.cachedProfile();
      if (cached != null) _profile = cached;
      unawaited(PetGameStore.loadProfile().then((p) {
        if (mounted) setState(() => _profile = p);
      }));
      final port = await PetGameStore.serverPort();
      if (!mounted) return;
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF09090B))
        ..addJavaScriptChannel('TrevixGame', onMessageReceived: (m) => _onMessage(m.message))
        ..setNavigationDelegate(NavigationDelegate(
          onWebResourceError: (e) {
            if ((e.isForMainFrame ?? true) && mounted) {
              setState(() {
                _phase = _Phase.error;
                _error = tr('No se pudo cargar el juego.');
              });
            }
          },
        ));
      await c.loadRequest(Uri.parse('http://127.0.0.1:$port/index.html'));
      setState(() {
        _web = c;
        _status = tr('Cargando el mundo de dragones…');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = e is PetGameOfflineException ? e.toString() : tr('No se pudo preparar el juego.');
      });
    }
  }

  /// En Android el modo por defecto copia cada fotograma del WebView a una textura de Flutter,
  /// lo que da tirones con WebGL a pantalla completa; la composición híbrida lo dibuja nativo.
  Widget _gameView(WebViewController c) {
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(controller: platform, displayWithHybridComposition: true),
      );
    }
    return WebViewWidget(controller: c);
  }

  Future<void> _js(String code) async {
    try {
      await _web?.runJavaScript(code);
    } catch (_) {}
  }

  void _onMessage(String raw) {
    if (!mounted) return;
    Map<String, dynamic> j;
    try {
      j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }
    switch (j['t']) {
      case 'loading':
        final p = (j['p'] as num?)?.toDouble() ?? 0;
        setState(() {
          _progress = p;
          _status = tr('Cargando el mundo de dragones…');
        });
      case 'ready':
        _gameReady = true;
        _sendInsets();
        _toMenu();
      case 'pause':
        if (_phase == _Phase.playing) _pause();
      case 'over':
        unawaited(_onOver(j));
    }
  }

  void _sendInsets() {
    final pad = MediaQuery.of(context).viewPadding;
    _insetsSent = true;
    _js('TG.setInsets(${pad.top.round()}, ${pad.bottom.round()})');
  }

  void _toMenu() {
    _js('TG.menu(${_profile.level})');
    setState(() => _phase = _Phase.menu);
  }

  void _play() {
    final p = _profile;
    _js('TG.start({level:${p.level}, best:${p.bestScore}, points:${p.totalPoints}, levelMin:${p.current.min}, levelNext:${p.next?.min ?? 0}})');
    setState(() => _phase = _Phase.playing);
  }

  /// Termina la partida en curso; se guarda igual que al perder.
  void _endRun({required bool exit}) {
    _exitAfterSave = exit;
    _js('TG.quit()');
    _exitFallback?.cancel();
    if (exit) {
      _exitFallback = Timer(const Duration(milliseconds: 900), () {
        if (mounted) Navigator.of(context).pop();
      });
    }
  }

  void _pause() {
    _js('TG.pause()');
    setState(() => _phase = _Phase.paused);
  }

  void _resume() {
    _js('TG.resume()');
    setState(() => _phase = _Phase.playing);
  }

  Future<void> _onOver(Map<String, dynamic> j) async {
    if (_phase == _Phase.results) return;
    int n(String k) => ((j[k] as num?) ?? 0).toInt();
    final run = PetGameRun(
      runId: PetGameRun.newId(),
      score: n('score'),
      coins: n('coins'),
      distance: n('distance'),
      enemies: n('enemies'),
      duration: n('duration'),
    );
    final quit = j['quit'] == true;
    final worthSaving = run.score > 0 || run.duration >= 3;
    if (quit && _exitAfterSave) {
      _exitFallback?.cancel();
      if (worthSaving) unawaited(PetGameStore.submitRun(run));
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final before = _profile;
    setState(() {
      _lastRun = run;
      _lastKills = n('kills');
      _before = before;
      _after = null;
      _newRecord = run.score > before.bestScore && run.score > 0;
      _saving = worthSaving;
      _savedOffline = false;
      _phase = _Phase.results;
    });
    if (!worthSaving) return;
    final after = await PetGameStore.submitRun(run);
    final pending = await PetGameStore.hasPending();
    if (!mounted) return;
    setState(() {
      _after = after;
      _profile = after;
      _saving = false;
      _savedOffline = pending;
    });
  }

  Future<bool> _onBack() async {
    switch (_phase) {
      case _Phase.playing:
        _pause();
        return false;
      case _Phase.paused:
        _resume();
        return false;
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_gameReady && !_insetsSent) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _sendInsets() : null);
    final pad = MediaQuery.of(context).viewPadding;
    return PopScope(
      canPop: _phase != _Phase.playing && _phase != _Phase.paused,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _onBack();
      },
      child: TxDark.scope(
        context,
        Scaffold(
          backgroundColor: TxDark.bg,
          body: Stack(fit: StackFit.expand, children: [
            if (_web != null) _gameView(_web!),
            if (_phase == _Phase.menu) _menuOverlay(pad),
            if (_phase == _Phase.paused) _pauseOverlay(),
            if (_phase == _Phase.results) _resultsOverlay(pad),
            if (_phase == _Phase.loading || (_phase != _Phase.error && !_gameReady)) _loadingOverlay(),
            if (_phase == _Phase.error) _errorOverlay(),
          ]),
        ),
      ),
    );
  }

  // ───────────── overlays ─────────────

  Widget _glass({required Widget child, EdgeInsets padding = const EdgeInsets.all(18), double radius = Tx.radiusXl}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xE60F0F12),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Tx.alpha(Tx.purple500, .3)),
        boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .3), blurRadius: 30, offset: const Offset(0, 10))],
      ),
      child: child,
    );
  }

  Widget _loadingOverlay() {
    return Container(
      color: TxDark.bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const TrevixLogo(size: 64, glow: true),
        const SizedBox(height: 18),
        GradientText('TREVIX DRAGON', style: TxDark.display(26, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(_status, textAlign: TextAlign.center, style: TxDark.body(13.5, color: TxDark.muted)),
        const SizedBox(height: 18),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 8,
            child: Stack(children: [
              Container(color: TxDark.surface3),
              FractionallySizedBox(
                widthFactor: _progress.clamp(0.02, 1.0),
                child: Container(decoration: BoxDecoration(gradient: Tx.brand)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Text(tr('Los recursos se guardan en tu teléfono para jugar sin conexión.'), textAlign: TextAlign.center, style: TxDark.body(12, color: TxDark.subtle, height: 1.35)),
      ]),
    );
  }

  Widget _errorOverlay() {
    return Container(
      color: TxDark.bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(CupertinoIcons.wifi_slash, size: 44, color: Tx.purple500),
        const SizedBox(height: 14),
        Text(_error ?? tr('Algo salió mal.'), textAlign: TextAlign.center, style: TxDark.body(15, height: 1.4)),
        const SizedBox(height: 20),
        GradientButton(label: tr('Reintentar'), onPressed: _boot, expand: false),
        const SizedBox(height: 10),
        SoftButton(label: tr('Volver'), onPressed: () => Navigator.of(context).pop()),
      ]),
    );
  }

  Widget _levelBar(PetGameProfile p, {double? value}) {
    final next = p.next;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('${tr('Nivel')} ${p.level} · ${tr(p.levelName)}', style: TxDark.body(13.5, weight: FontWeight.w800)),
        const Spacer(),
        Text(next == null ? tr('Máximo') : '${p.totalPoints}/${next.min}', style: TxDark.body(12, weight: FontWeight.w700, color: TxDark.muted)),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 10,
          child: Stack(children: [
            Container(color: TxDark.surface3),
            FractionallySizedBox(
              widthFactor: (value ?? p.progress).clamp(0.02, 1.0),
              child: Container(decoration: BoxDecoration(gradient: Tx.brand)),
            ),
          ]),
        ),
      ),
      if (next != null) ...[
        const SizedBox(height: 6),
        Text(tr('Próximo: {name}', {'name': tr(next.name)}), style: TxDark.body(11.5, color: TxDark.subtle)),
      ],
    ]);
  }

  Widget _stat(String label, String value, {Color? color}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: TxDark.surface3, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: TxDark.border)),
        child: Column(children: [
          Text(value, style: TxDark.display(18, weight: FontWeight.w800, color: color ?? TxDark.text)),
          const SizedBox(height: 2),
          Text(label, style: TxDark.body(11, color: TxDark.muted)),
        ]),
      ),
    );
  }

  Widget _menuOverlay(EdgeInsets pad) {
    return Positioned.fill(
      child: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, pad.top + 10, 16, 0),
          child: Row(children: [
            Container(
              decoration: BoxDecoration(color: const Color(0x990F0F12), shape: BoxShape.circle, border: Border.all(color: TxDark.borderStrong)),
              child: IconButton(
                icon: const Icon(CupertinoIcons.xmark, size: 18, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: const Color(0x990F0F12), borderRadius: BorderRadius.circular(99), border: Border.all(color: TxDark.borderStrong)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🏆', style: TextStyle(fontSize: 15)),
                const SizedBox(width: 6),
                Text('${tr('Récord')} ${_profile.bestScore}', style: TxDark.body(13, weight: FontWeight.w800)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        GradientText('TREVIX DRAGON', style: TxDark.display(30, weight: FontWeight.w800, height: 1.1)),
        Text(tr('Conecta. Vuela. Descubre.'), style: TxDark.body(13.5, color: Colors.white70)),
        const Spacer(),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, pad.bottom + 16),
          child: _glass(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _levelBar(_profile),
              const SizedBox(height: 14),
              Row(children: [
                _stat(tr('Monedas'), '${_profile.totalCoins}'),
                const SizedBox(width: 8),
                _stat(tr('Mejor distancia'), '${_profile.bestDistance} m'),
                const SizedBox(width: 8),
                _stat(tr('Partidas'), '${_profile.gamesPlayed}'),
              ]),
              const SizedBox(height: 14),
              Text(
                tr('Desliza para volar y toca dos veces la pantalla para lanzar fuego 🔥. Recoge monedas, gemas, cofres y poderes (🧲 Imán, 🛡️ Escudo, ⚡ Impulso, ×2 Multiplicador, 💚 Energía). Esquiva rayos, rocas y criaturas que atacan mientras el mundo pasa del día a la noche y por las cuatro estaciones.'),
                style: TxDark.body(12.5, color: TxDark.muted, height: 1.4),
              ),
              const SizedBox(height: 14),
              GradientButton(label: tr('Jugar'), icon: CupertinoIcons.play_fill, onPressed: _play),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _pauseOverlay() {
    return Positioned.fill(
      child: Container(
        color: const Color(0xAA000000),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: _glass(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Pausa'), textAlign: TextAlign.center, style: TxDark.display(24, weight: FontWeight.w800)),
            const SizedBox(height: 16),
            GradientButton(label: tr('Continuar'), icon: CupertinoIcons.play_fill, onPressed: _resume),
            const SizedBox(height: 10),
            SoftButton(label: tr('Terminar y ver resultados'), expand: true, height: 48, onPressed: () => _endRun(exit: false)),
            const SizedBox(height: 10),
            SoftButton(label: tr('Salir a TREVIX'), expand: true, height: 48, onPressed: () => _endRun(exit: true)),
            const SizedBox(height: 10),
            Text(tr('Tus puntos de esta partida se guardan al salir.'), textAlign: TextAlign.center, style: TxDark.body(12, color: TxDark.subtle)),
          ]),
        ),
      ),
    );
  }

  Widget _resultsOverlay(EdgeInsets pad) {
    final run = _lastRun;
    final before = _before ?? _profile;
    final after = _after;
    if (run == null) return const SizedBox.shrink();
    final leveled = after != null && after.level > before.level;
    final shown = after ?? before;
    return Positioned.fill(
      child: Container(
        color: const Color(0xCC000000),
        alignment: Alignment.center,
        padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, pad.bottom + 12),
        child: SingleChildScrollView(
          child: _glass(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GradientText(tr('¡Fin del vuelo!'), align: TextAlign.center, style: TxDark.display(26, weight: FontWeight.w800)),
              if (_newRecord) ...[
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(99)),
                    child: Text('🏆 ${tr('¡Nuevo récord personal!')}', style: TxDark.body(12.5, weight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Center(child: Text('${run.score}', style: TxDark.display(52, weight: FontWeight.w800, height: 1))),
              Center(child: Text(tr('puntos'), style: TxDark.body(13, color: TxDark.muted))),
              const SizedBox(height: 14),
              Row(children: [
                _stat(tr('Monedas'), '${run.coins}'),
                const SizedBox(width: 8),
                _stat(tr('Distancia'), '${run.distance} m'),
                const SizedBox(width: 8),
                _stat(tr('Enemigos'), '${run.enemies}'),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                _stat(tr('Derribados'), '$_lastKills'),
                const SizedBox(width: 8),
                _stat(tr('Tiempo'), '${run.duration ~/ 60}:${(run.duration % 60).toString().padLeft(2, '0')}'),
              ]),
              const SizedBox(height: 8),
              Text('${tr('Récord personal')}: ${shown.bestScore}', textAlign: TextAlign.center, style: TxDark.body(12.5, color: TxDark.muted)),
              if (_saving || _savedOffline) ...[
                const SizedBox(height: 4),
                Text(
                  _saving ? tr('Guardando tus puntos…') : tr('Sin conexión: tus puntos se sincronizarán al volver a conectarte.'),
                  textAlign: TextAlign.center,
                  style: TxDark.body(11.5, color: TxDark.subtle),
                ),
              ],
              const SizedBox(height: 16),
              TweenAnimationBuilder<double>(
                key: ValueKey(after == null ? 'a' : 'b'),
                tween: Tween(begin: before.level == shown.level ? before.progress : 0.0, end: shown.progress),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => _levelBar(shown, value: v),
              ),
              if (leveled) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.alpha(Tx.purple500, .4))),
                  child: Text(
                    '🐉 ${tr('¡Tu dragón subió de nivel!')}\n${tr(after.levelName)}',
                    textAlign: TextAlign.center,
                    style: TxDark.body(14, weight: FontWeight.w800, height: 1.35),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              GradientButton(label: tr('Jugar de nuevo'), icon: CupertinoIcons.arrow_clockwise, loading: _saving, onPressed: _saving ? null : _play),
              const SizedBox(height: 10),
              SoftButton(label: tr('Volver a TREVIX'), expand: true, height: 48, onPressed: () => Navigator.of(context).pop()),
            ]),
          ),
        ),
      ),
    );
  }
}
