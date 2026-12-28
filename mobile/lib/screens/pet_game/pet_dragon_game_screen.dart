import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/pet_game.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';
import 'pet_game_ui.dart';

import '../../widgets/emoji_text.dart';
/// Abre THE BATTLE DRAGONS (minijuego oficial) a pantalla completa.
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
  bool _retried = false;
  bool _guide = false;
  Timer? _exitFallback;
  Timer? _readyWatchdog;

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
    _readyWatchdog?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _phase == _Phase.playing) _pause();
  }

  Future<void> _boot() async {
    _retried = false;
    _gameReady = false;
    setState(() {
      _phase = _Phase.loading;
      _progress = 0;
      _error = null;
      _status = tr('Preparando THE BATTLE DRAGONS…');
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
      late final WebViewController c;
      c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF09090B))
        ..addJavaScriptChannel('TrevixGame', onMessageReceived: (m) => _onMessage(m.message))
        ..setNavigationDelegate(NavigationDelegate(
          onWebResourceError: (e) {
            if (!(e.isForMainFrame ?? true) || !mounted || _gameReady) return;
            if (!_retried) {
              _retried = true;
              unawaited(_reloadFresh(c));
              return;
            }
            setState(() {
              _phase = _Phase.error;
              _error = tr('No se pudo cargar el juego.');
            });
          },
        ));
      await c.loadRequest(Uri.parse('http://127.0.0.1:$port/index.html'));
      _readyWatchdog?.cancel();
      _readyWatchdog = Timer(const Duration(seconds: 60), () {
        if (!mounted || _gameReady || _phase == _Phase.error) return;
        if (!_retried) {
          _retried = true;
          unawaited(_reloadFresh(c));
        } else {
          setState(() {
            _phase = _Phase.error;
            _error = tr('No se pudo cargar el juego.');
          });
        }
      });
      if (!mounted) return;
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

  /// Primer fallo al cargar: levanta otro servidor local y recarga sin mostrar error.
  Future<void> _reloadFresh(WebViewController c) async {
    try {
      final port = await PetGameStore.serverPort(fresh: true);
      await c.loadRequest(Uri.parse('http://127.0.0.1:$port/index.html'));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = tr('No se pudo cargar el juego.');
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
    if (_guide) {
      setState(() => _guide = false);
      return false;
    }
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
      canPop: _phase != _Phase.playing && _phase != _Phase.paused && !_guide,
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
            if (_phase == _Phase.menu && _guide) GameGuideOverlay(padding: pad, onClose: () => setState(() => _guide = false)),
            if (_phase == _Phase.loading || (_phase != _Phase.error && !_gameReady)) _loadingOverlay(),
            if (_phase == _Phase.error) _errorOverlay(),
          ]),
        ),
      ),
    );
  }

  // ───────────── overlays ─────────────

  Widget _loadingOverlay() {
    final pad = MediaQuery.of(context).viewPadding;
    return Container(
      color: TxDark.bg,
      padding: EdgeInsets.fromLTRB(40, 0, 40, pad.bottom + 18),
      child: Column(children: [
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const TrevixLogo(size: 64, glow: true),
            const SizedBox(height: 18),
            const GameTitle(size: 28),
            const SizedBox(height: 18),
            Text(_status, textAlign: TextAlign.center, style: TxDark.body(13.5, color: TxDark.muted)),
            const SizedBox(height: 14),
            GameXpBar(value: _progress, height: 10),
            const SizedBox(height: 10),
            Text(tr('Los recursos se guardan en tu teléfono para jugar sin conexión.'), textAlign: TextAlign.center, style: TxDark.body(12, color: TxDark.subtle, height: 1.35)),
          ]),
        ),
        const GameCopyright(full: true),
      ]),
    );
  }

  Widget _errorOverlay() {
    return Container(
      color: TxDark.bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 44, color: Tx.purple500),
        const SizedBox(height: 14),
        Text(_error ?? tr('Algo salió mal.'), textAlign: TextAlign.center, style: TxDark.body(15, height: 1.4)),
        const SizedBox(height: 20),
        GamePlayButton(label: tr('Reintentar'), icon: CupertinoIcons.arrow_clockwise, pulse: false, onPressed: _boot),
        const SizedBox(height: 10),
        SoftButton(label: tr('Volver'), onPressed: () => Navigator.of(context).pop()),
      ]),
    );
  }

  Widget _topBar(EdgeInsets pad) {
    BoxDecoration glass(BoxShape shape) => BoxDecoration(
          color: const Color(0x990F0F12),
          shape: shape,
          borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(99),
          border: Border.all(color: TxDark.borderStrong),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, pad.top + 10, 16, 0),
      child: Row(children: [
        Container(
          decoration: glass(BoxShape.circle),
          child: IconButton(
            icon: const Icon(CupertinoIcons.xmark, size: 18, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: glass(BoxShape.rectangle),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            TxEmojiText('🏆', style: TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Text('${tr('Récord')} ${grouped(_profile.bestScore)}', style: TxDark.body(13, weight: FontWeight.w800)),
          ]),
        ),
      ]),
    );
  }

  Widget _menuOverlay(EdgeInsets pad) {
    final p = _profile;
    return Positioned.fill(
      child: Column(children: [
        _topBar(pad),
        const SizedBox(height: 16),
        const GameTitle(),
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(14, 12, 14, pad.bottom + 10),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                GamePanel(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    GameLevelCard(profile: p),
                    const SizedBox(height: 14),
                    Row(children: [
                      GameStatTile(icon: '🪙', value: grouped(p.totalCoins), label: tr('Monedas'), accent: Tx.warning),
                      const SizedBox(width: 8),
                      GameStatTile(icon: '📍', value: km(p.bestDistance), label: tr('Mejor distancia'), accent: Tx.cyan),
                      const SizedBox(width: 8),
                      GameStatTile(icon: '🎮', value: grouped(p.gamesPlayed), label: tr('Partidas'), accent: Tx.purple500),
                    ]),
                    const SizedBox(height: 14),
                    GameQuickTips(onMore: () => setState(() => _guide = true), compact: MediaQuery.of(context).size.height < 720),
                    const SizedBox(height: 16),
                    GamePlayButton(label: tr('Jugar'), onPressed: _play),
                  ]),
                ),
                const SizedBox(height: 10),
                const GameCopyright(),
              ]),
            ),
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
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GamePanel(
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GradientText(tr('Pausa'), align: TextAlign.center, style: TxDark.display(26, weight: FontWeight.w800)),
              const SizedBox(height: 16),
              GamePlayButton(label: tr('Continuar'), pulse: false, onPressed: _resume),
              const SizedBox(height: 10),
              SoftButton(label: tr('Terminar y ver resultados'), expand: true, height: 48, onPressed: () => _endRun(exit: false)),
              const SizedBox(height: 10),
              SoftButton(label: tr('Salir a TREVIX'), expand: true, height: 48, onPressed: () => _endRun(exit: true)),
              const SizedBox(height: 10),
              Text(tr('Tus puntos de esta partida se guardan al salir.'), textAlign: TextAlign.center, style: TxDark.body(12, color: TxDark.subtle)),
            ]),
          ),
          const SizedBox(height: 12),
          const GameCopyright(),
        ]),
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
        padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 12),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            GamePanel(
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                GradientText(tr('¡Fin del vuelo!'), align: TextAlign.center, style: TxDark.display(26, weight: FontWeight.w800)),
                if (_newRecord) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(99)),
                      child: TxEmojiText('🏆 ${tr('¡Nuevo récord personal!')}', style: TxDark.body(12.5, weight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Center(child: GradientText(grouped(run.score), style: TxDark.display(54, weight: FontWeight.w800, height: 1))),
                Center(child: Text(tr('puntos'), style: TxDark.body(13, color: TxDark.muted))),
                const SizedBox(height: 14),
                Row(children: [
                  GameStatTile(icon: '🪙', value: grouped(run.coins), label: tr('Monedas'), accent: Tx.warning),
                  const SizedBox(width: 8),
                  GameStatTile(icon: '📍', value: km(run.distance), label: tr('Distancia'), accent: Tx.cyan),
                  const SizedBox(width: 8),
                  GameStatTile(icon: '⏱️', value: clock(run.duration), label: tr('Tiempo'), accent: Tx.purple500),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  GameStatTile(icon: '🔥', value: grouped(_lastKills), label: tr('Derribados'), accent: Tx.danger),
                  const SizedBox(width: 8),
                  GameStatTile(icon: '👾', value: grouped(run.enemies), label: tr('Enemigos'), accent: Tx.success),
                ]),
                const SizedBox(height: 8),
                Text('${tr('Récord personal')}: ${grouped(shown.bestScore)}', textAlign: TextAlign.center, style: TxDark.body(12.5, color: TxDark.muted)),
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
                  builder: (_, v, __) => GameLevelCard(profile: shown, value: v),
                ),
                if (leveled) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.alpha(Tx.purple500, .4))),
                    child: TxEmojiText(
                      '🐉 ${tr('¡Tu dragón subió de nivel!')}\n${tr(after.levelName)}',
                      textAlign: TextAlign.center,
                      style: TxDark.body(14, weight: FontWeight.w800, height: 1.35),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                GamePlayButton(label: tr('Jugar de nuevo'), icon: CupertinoIcons.arrow_clockwise, loading: _saving, pulse: false, onPressed: _saving ? null : _play),
                const SizedBox(height: 10),
                SoftButton(label: tr('Volver a TREVIX'), expand: true, height: 48, onPressed: () => Navigator.of(context).pop()),
              ]),
            ),
            const SizedBox(height: 10),
            const GameCopyright(),
          ]),
        ),
      ),
    );
  }
}
