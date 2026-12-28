import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'api.dart';
import 'chat_sender.dart';
import 'config.dart';
import 'deeplinks.dart';
import 'e2ee.dart';
import 'i18n.dart';
import 'livekit_incoming.dart';

/// Avisos push con Firebase Cloud Messaging (plan gratuito), con la app abierta, en segundo plano o cerrada.
/// Android (android_overrides/.../Fcm.kt): el aviso despierta la app, que consulta GET me/push y muestra lo nuevo con
/// foto, «Responder» y «Marcar como leído», sin aviso fijo. iPhone (packages/trevix_fcm): el servidor arma los avisos y
/// Apple los entrega por APNs. Los datos de Firebase llegan del servidor (app/config → push); sin ellos, o si el
/// teléfono no puede usar Firebase, siguen los avisos propios de TREVIX (core/push.dart y core/background.dart).
class FcmPush {
  FcmPush._();

  static const _channel = MethodChannel('trevix/fcm');
  static const activeKey = 'trevix_fcm_active';

  /// Datos públicos de Firebase que entrega el servidor (AppState los guarda al leer app/config).
  static Json config = {};

  /// Los avisos llegan por Firebase en este teléfono.
  static bool active = false;
  static bool _listening = false;

  /// GET me/counts al recibir un push de actividad (antes de mostrar el aviso del sistema).
  static void Function()? onActivitySync;

  /// Cuenta activa, para enviar las respuestas escritas desde un aviso de iPhone.
  static int? userId;
  static int? _badge;
  static bool _replying = false;

  static String get _platform => Platform.isIOS ? 'ios' : 'android';

  static bool get supported => (Platform.isAndroid || Platform.isIOS) && asMap(config[_platform]).isNotEmpty;

  /// Registra el teléfono en Firebase y en TREVIX. Devuelve true si los avisos ya llegan por Firebase.
  static Future<bool> start() async {
    final app = asMap(config[_platform]);
    final token = api.token;
    if (app.isEmpty || token == null || token.isEmpty) return _deactivate();
    _listen();
    String? fcmToken;
    try {
      fcmToken = await _channel.invokeMethod<String>('register', {
        'app_id': asStr(app['app_id']),
        'api_key': asStr(app['api_key']),
        'project_id': asStr(config['project_id']),
        'sender_id': asStr(config['sender_id']),
        'token': token,
        'api': AppConfig.apiBase,
      }).timeout(const Duration(seconds: 20));
    } catch (_) {}
    if (fcmToken == null || fcmToken.isEmpty || !await _register(fcmToken)) return _deactivate();
    try {
      await _channel.invokeMethod<void>('activate');
      if (Platform.isIOS) {
        await _channel.invokeMethod<void>('labels', {
          'reply': tr('Responder'),
          'send': tr('Enviar'),
          'hint': tr('Escribe una respuesta…'),
          'read': tr('Marcar como leído'),
          'like': tr('Me gusta'),
          'follow': tr('Seguir'),
          'join': tr('Unirse'),
          'not_interested': tr('No me interesa'),
          'accept': tr('Aceptar'),
          'reject': tr('Rechazar'),
          'pending': tr('Tu respuesta está lista para enviarse'),
          'pending_tap': tr('Toca para abrir el chat y enviarla.'),
          'failed': tr('No se pudo completar la acción'),
          'failed_tap': tr('Toca para abrir TREVIX e intentarlo de nuevo.'),
        });
      }
    } catch (_) {}
    _badge = null;
    active = true;
    await (await SharedPreferences.getInstance()).setBool(activeKey, true);
    return true;
  }

  /// Guarda el token en TREVIX. false si no se pudo o si los últimos envíos a este teléfono fallaron (entonces la app
  /// sigue revisando por su cuenta para no perder avisos).
  static Future<bool> _register(String fcmToken) async {
    try {
      final res = await api.post('me/push/devices', {'token': fcmToken, 'platform': _platform, 'app_version': AppConfig.version});
      return asStr(res.map['delivery']) != 'failing';
    } catch (_) {
      return false;
    }
  }

  /// Firebase renovó el token (iPhone; en Android lo registra el servicio nativo).
  /// También recibe `livekit_call` desde Android nativo.
  static void _listen() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'token' && active && api.token != null && call.arguments is String) {
        await _register(call.arguments as String);
        return;
      }
      if (call.method == 'livekit_call') {
        final args = call.arguments;
        if (args is Map) {
          LiveKitIncoming.instance.hintFromPush(Map<String, dynamic>.from(args));
        } else if (args is String) {
          final id = int.tryParse(args);
          if (id != null && id > 0) LiveKitIncoming.instance.hint(id);
        }
        return;
      }
      if (call.method == 'call_hangup') {
        final id = int.tryParse('${call.arguments}');
        if (id != null && id > 0) LiveKitIncoming.instance.hangupRequests.add(id);
        return;
      }
      if (call.method == 'activity_sync') {
        Future.microtask(() => onActivitySync?.call());
        return;
      }
      if (call.method == 'pending_replies') {
        await sendPendingReplies();
        return;
      }
      if (call.method == 'open_link' && call.arguments is String) {
        DeepLinks.instance.receive(call.arguments as String);
        return;
      }
    });
  }

  /// Recoge un enlace de notificación pendiente si la app arrancó desde cero (cold start).
  static Future<void> consumePendingLink() async {
    try {
      final link = await _channel.invokeMethod<String>('consume_pending_link');
      if (link != null && link.isNotEmpty) DeepLinks.instance.receive(link);
    } catch (_) {}
  }

  /// Envía con el cifrado del chat las respuestas escritas desde avisos de iPhone. [openChat] abre el chat cuando el
  /// envío quedó pendiente y se completa al volver a la app.
  static Future<void> sendPendingReplies({bool openChat = false}) async {
    final uid = userId;
    if (!Platform.isIOS || _replying || uid == null || api.token == null) return;
    _replying = true;
    try {
      _listen();
      await _channel.invokeMethod<void>('ready_replies');
      final pending = await _channel.invokeListMethod<Object?>('take_replies') ?? const [];
      var opened = false;
      for (final raw in pending.whereType<Map>()) {
        final chat = asInt(raw['conversation_id']);
        final text = asStr(raw['text']).trim();
        if (chat < 1 || text.isEmpty) continue;
        var ok = false;
        try {
          if (!e2ee.ready) await e2ee.load(uid);
          final keys = await e2ee.chatKeys(chat, refresh: true);
          await ChatSender.send(conversationId: chat, chatEncrypted: keys.e2ee, myId: uid, out: Outgoing(text: text));
          ok = true;
          unawaited(api.post('conversations/$chat/read', {}).then((_) {}, onError: (_) {}));
        } catch (_) {
          if (!openChat) {
            await _channel.invokeMethod<void>('queue_reply', {'conversation_id': '$chat', 'text': text});
          }
        }
        if (openChat && !opened) {
          opened = true;
          DeepLinks.instance.receive('trevix://open/messages.php?c=$chat');
        }
        if (ok) onActivitySync?.call();
      }
    } catch (_) {
    } finally {
      _replying = false;
    }
  }

  /// Contador del icono en iPhone.
  static Future<void> badge(Counts counts) async {
    final n = counts.notifications + counts.messages;
    if (!Platform.isIOS || !active || n == _badge) return;
    _badge = n;
    try {
      await _channel.invokeMethod<void>('badge', {'count': n});
    } catch (_) {}
  }

  static Future<bool> _deactivate() async {
    active = false;
    await (await SharedPreferences.getInstance()).setBool(activeKey, false);
    return false;
  }

  /// Al salir de la cuenta: el token de este teléfono deja de valer (cerrar sesión ya lo borra en el servidor).
  static Future<void> stop() async {
    final was = active;
    await _deactivate();
    _badge = null;
    if (Platform.isIOS) userId = null;
    if ((!was && !Platform.isIOS) || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _channel.invokeMethod<void>('delete').timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  /// Chat abierto en pantalla en iPhone (0 = ninguno): sus avisos no se muestran con la app abierta.
  static Future<void> activeChat(int id) async {
    if (!Platform.isIOS || !active) return;
    try {
      await _channel.invokeMethod<void>('activeChat', {'id': id});
    } catch (_) {}
  }
}
