import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Inclinación del teléfono entre -1 y 1 en cada eje. Vuelve despacio al centro cuando se sostiene quieto.
class DeviceTilt extends ValueNotifier<Offset> {
  DeviceTilt() : super(Offset.zero);

  StreamSubscription<AccelerometerEvent>? _sub;
  Offset? _base;

  void start() {
    if (_sub != null || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
        _onEvent,
        onError: (Object _) => stop(),
        cancelOnError: true,
      );
    } catch (_) {
      _sub = null;
    }
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    _base = null;
  }

  void _onEvent(AccelerometerEvent e) {
    final now = Offset(e.x, e.y);
    final base = _base == null ? now : Offset.lerp(_base!, now, .012)!;
    _base = base;
    final d = now - base;
    final target = Offset((d.dx / 3).clamp(-1.0, 1.0), (-d.dy / 3).clamp(-1.0, 1.0));
    final next = Offset.lerp(value, target, .14)!;
    if ((next - value).distance < .002) return;
    value = next;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
