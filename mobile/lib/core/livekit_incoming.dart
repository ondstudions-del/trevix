import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/models.dart';
import 'api.dart';
import 'background.dart';
import 'livekit_api.dart';
import 'session.dart';

/// Detecta llamadas entrantes (poll + despertar por Firebase).
class LiveKitIncoming extends ChangeNotifier {
  LiveKitIncoming._();

  static final instance = LiveKitIncoming._();

  LiveKitSession? _ringing;
  Timer? _timer;
  int _lastSeenId = 0;

  LiveKitSession? get ringing => _ringing;

  /// Llamada que se contesta sola al abrir la pantalla (se tocó «Contestar» en la notificación).
  int autoAnswerId = 0;

  /// «Colgar» desde el aviso de llamada en curso (id de la sesión).
  final hangupRequests = StreamController<int>.broadcast();

  void requestAnswer(int sessionId) {
    if (sessionId < 1) return;
    autoAnswerId = sessionId;
    hint(sessionId);
  }

  bool consumeAutoAnswer(int sessionId) {
    if (autoAnswerId != sessionId) return false;
    autoAnswerId = 0;
    return true;
  }

  void bind(AppState state) {
    _timer?.cancel();
    _ringing = null;
    if (!state.signedIn) return;
    final lk = LiveKitConfig.fromAppConfig(state.config);
    if (lk == null || !lk.ready) return;
    // Las llamadas entrantes llegan al instante por push (hintFromPush); el sondeo es solo de respaldo.
    var tick = 0;
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      tick++;
      final life = WidgetsBinding.instance.lifecycleState;
      final hidden = life != null && life != AppLifecycleState.resumed;
      if (_ringing == null && (BackgroundNotices.instant || hidden) && tick % 3 != 0) return;
      _poll();
    });
    _poll();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _ringing = null;
    notifyListeners();
  }

  /// Llamada explícita desde Firebase (datos `livekit_call`).
  void hint(int sessionId) {
    if (sessionId < 1) return;
    hintFromPush({'session_id': '$sessionId'});
  }

  /// Datos push / notificación: muestra la UI al momento y confirma con la API.
  void hintFromPush(Map<String, dynamic> data) {
    final session = LiveKitSession.fromPush(data);
    if (session.id < 1) return;
    if (session.id == _lastSeenId) return;
    _ringing = session;
    notifyListeners();
    _poll(preferId: session.id);
  }

  void clear() {
    _ringing = null;
    notifyListeners();
  }

  Future<void> _poll({int? preferId}) async {
    if (api.token == null || api.token!.isEmpty) return;
    try {
      LiveKitSession? session;
      if (preferId != null && preferId > 0) {
        try {
          final shown = await liveKitShow(preferId);
          if (shown.status == 'ringing' && (shown.kind == 'audio' || shown.kind == 'video')) {
            session = shown;
          }
        } catch (_) {}
      }
      if (session == null) {
        final payload = await liveKitIncomingPayload();
        final call = asMap(payload['call']);
        if (call.isEmpty) {
          if (preferId != null && preferId > 0 && _ringing?.id == preferId) {
            return;
          }
          if (_ringing != null) {
            _ringing = null;
            notifyListeners();
          }
          return;
        }
        session = LiveKitSession.fromJson(call);
      }
      if (session.id != _lastSeenId || _ringing?.id != session.id) {
        _ringing = session;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> dismissed(int sessionId) async {
    if (_ringing?.id == sessionId) {
      _lastSeenId = sessionId;
      _ringing = null;
      notifyListeners();
    }
  }
}
