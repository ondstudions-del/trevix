import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Conectividad real: la app puede usarse sin red y muestra «Offline» hasta recuperar Internet.
class NetworkStatus extends ChangeNotifier {
  NetworkStatus._();

  static final NetworkStatus instance = NetworkStatus._();

  final _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _online = true;
  bool _mobile = false;

  bool get online => _online;

  /// La conexión actual usa datos móviles.
  bool get mobile => _mobile;

  Future<void> start() async {
    final first = await _connectivity.checkConnectivity();
    _online = _hasLink(first);
    _mobile = _isMobile(first);
    _sub ??= _connectivity.onConnectivityChanged.listen((r) {
      final next = _hasLink(r);
      final mobile = _isMobile(r);
      if (next == _online && mobile == _mobile) return;
      _online = next;
      _mobile = mobile;
      notifyListeners();
    });
    notifyListeners();
  }

  bool _hasLink(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  bool _isMobile(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.mobile) &&
      !results.contains(ConnectivityResult.wifi) &&
      !results.contains(ConnectivityResult.ethernet);

  @visibleForTesting
  void setMobileForTesting(bool value) {
    _mobile = value;
    notifyListeners();
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

/// Decide si un sondeo periódico debe consultar ahora: más espaciado con push activo o con la pantalla oculta.
class PollPace {
  int _tick = 0;

  bool due(BuildContext context, {required bool push}) {
    _tick++;
    final life = WidgetsBinding.instance.lifecycleState;
    final hidden = (life != null && life != AppLifecycleState.resumed) ||
        !TickerMode.of(context) ||
        !(ModalRoute.of(context)?.isCurrent ?? true);
    if (hidden) return _tick % 6 == 0;
    if (push || DataSaver.instance.active) return _tick % 3 == 0;
    return true;
  }
}

enum DataSaverMode { auto, always, never }

/// Ahorro de datos: Automático (con datos móviles), Siempre o Nunca.
class DataSaver extends ChangeNotifier {
  DataSaver._() {
    NetworkStatus.instance.addListener(notifyListeners);
  }

  static final DataSaver instance = DataSaver._();
  static const _key = 'trevix_data_saver';

  DataSaverMode _mode = DataSaverMode.auto;
  DataSaverMode get mode => _mode;

  bool get active => switch (_mode) {
        DataSaverMode.always => true,
        DataSaverMode.never => false,
        DataSaverMode.auto => NetworkStatus.instance.mobile,
      };

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      _mode = DataSaverMode.values.where((m) => m.name == saved).firstOrNull ?? DataSaverMode.auto;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setMode(DataSaverMode mode) async {
    _mode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, mode.name);
    } catch (_) {}
  }
}
