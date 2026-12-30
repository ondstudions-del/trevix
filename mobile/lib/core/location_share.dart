import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../widgets/common.dart';
import 'api.dart';
import 'device.dart';
import 'i18n.dart';
import 'nav.dart';
import 'theme.dart';

/// Registra la última ubicación al entrar o volver a TREVIX, solo si la persona aceptó compartir su mapa.
class LocationShare {
  LocationShare._();

  static const every = Duration(minutes: 10);
  static bool _running = false;
  static int? _offFor;

  static String _askedKey(int uid) => 'trevix_map_asked_$uid';
  static String _sentKey(int uid) => 'trevix_map_sent_$uid';

  /// Al entrar o volver a la app. La primera vez pide permiso antes de enviar nada.
  static Future<void> onEnter(BuildContext context, int uid, {bool mayAsk = true}) async {
    if (_running || _offFor == uid) return;
    _running = true;
    final token = api.token;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(_sentKey(uid)) ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - last < every.inMilliseconds) return;
      final settings = (await api.get('me/chat-settings')).map;
      if (api.token != token) return;
      final audience = asStr(settings['map_audience'], 'friends');
      if (!asBool(settings['map_available']) || audience == 'nobody') {
        _offFor = uid;
        return;
      }
      if (!asBool(settings['map_consent'])) {
        if (prefs.getBool(_askedKey(uid)) == true) {
          _offFor = uid;
          return;
        }
        if (!mayAsk || !context.mounted) return;
        if (ModalRoute.of(context)?.isCurrent == false) return;
        await prefs.setBool(_askedKey(uid), true);
        if (!context.mounted) return;
        final ok = await askConsent(context, audience);
        if (api.token != token) return;
        if (!ok) {
          _offFor = uid;
          await api.patch('me/chat-settings', {'map_audience': 'nobody'});
          return;
        }
        await api.patch('me/chat-settings', {'map_consent': true});
        if (!await DeviceAccess.request(Access.location)) return;
      }
      await _send(uid, token, prefs);
    } catch (_) {
    } finally {
      _running = false;
    }
  }

  /// Tras activar el mapa desde los ajustes.
  static Future<bool> enable(int uid) async {
    _offFor = null;
    final token = api.token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_askedKey(uid), true);
    if (!await DeviceAccess.request(Access.location)) return false;
    unawaited(_send(uid, token, prefs).catchError((_) {}));
    return true;
  }

  static Future<void> forget(int uid) async {
    _offFor = uid;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_askedKey(uid), true);
    await prefs.remove(_sentKey(uid));
  }

  static Future<void> _send(int uid, String? token, SharedPreferences prefs) async {
    if (await DeviceAccess.state(Access.location) != AccessState.granted) return;
    if (!await Geolocator.isLocationServiceEnabled()) return;
    Position? pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
    } catch (_) {
      final known = await Geolocator.getLastKnownPosition();
      if (known != null && DateTime.now().difference(known.timestamp) < every) pos = known;
    }
    if (pos == null || api.token != token) return;
    await api.put('me/location', {'lat': pos.latitude, 'lng': pos.longitude, 'accuracy': pos.accuracy.round()});
    await prefs.setInt(_sentKey(uid), DateTime.now().millisecondsSinceEpoch);
  }

  /// Aviso previo: explica que se compartirá la ubicación precisa.
  static Future<bool> askConsent(BuildContext context, String audience) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => LocationConsentSheet(audience: audience),
    );
    return ok == true;
  }
}

class LocationConsentSheet extends StatelessWidget {
  const LocationConsentSheet({super.key, this.audience = 'friends'});

  final String audience;

  @override
  Widget build(BuildContext context) {
    Widget point(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 19, color: Tx.accent),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: Tx.body(14, color: Tx.muted, height: 1.35))),
          ]),
        );
    return SheetFrame(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(Tx.radiusLg)),
              child: const Icon(CupertinoIcons.map_pin_ellipse, size: 30, color: Colors.white),
            ),
          ),
          const SizedBox(height: 14),
          Text(tr('¿Compartir tu ubicación en el mapa?'), textAlign: TextAlign.center, style: Tx.display(20)),
          const SizedBox(height: 16),
          point(
            CupertinoIcons.location_fill,
            audience == 'followers'
                ? tr('Tus seguidores verán tu ubicación precisa en la información del chat.')
                : tr('Tus amigos verán tu ubicación precisa en la información del chat.'),
          ),
          point(CupertinoIcons.clock_fill, tr('Se actualiza cuando entras a TREVIX. No te seguimos en segundo plano.')),
          point(CupertinoIcons.slider_horizontal_3, tr('Puedes cambiarlo u ocultarlo cuando quieras en Ajustes › Chats y comunicación.')),
          const SizedBox(height: 6),
          GradientButton(label: tr('Compartir mi ubicación'), onPressed: () => Navigator.pop(context, true)),
          const SizedBox(height: 10),
          SoftButton(label: tr('No mostrar'), height: 46, expand: true, onPressed: () => Navigator.pop(context, false)),
        ]),
      ),
    );
  }
}
