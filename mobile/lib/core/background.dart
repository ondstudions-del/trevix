import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../models/models.dart';
import 'api.dart';
import 'device.dart';
import 'fcm.dart';
import 'i18n.dart';
import 'push.dart';

/// Avisos con la app cerrada o en segundo plano. Lo normal es que lleguen por Firebase Cloud Messaging (core/fcm.dart).
/// Si no se puede (sin datos de Firebase en el servidor, sin servicios de Google o sin APNs en el iPhone):
/// iOS despierta la app con «Actualización en segundo plano» (BGAppRefreshTask) y Android con WorkManager
/// cuando lo consideran oportuno —según el uso, la batería y la red, desde cada 15 minutos— y TREVIX consulta
/// notificaciones y mensajes nuevos para mostrarlos como avisos locales. Mientras los avisos lleguen al instante
/// (Firebase o, en Android, core/push.dart), esta revisión se cancela.
class BackgroundNotices {
  BackgroundNotices._();

  /// Debe coincidir con BGTaskSchedulerPermittedIdentifiers (Info.plist) y AppDelegate.
  static const task = 'com.ondsc.trevix.avisos';
  static const _lastNotification = 'trevix_bg_last_notification';
  static const _lastMessages = 'trevix_bg_last_messages';

  /// Los avisos llegan al instante por su cuenta —por Firebase (core/fcm.dart) o, en Android sin Firebase, con
  /// PushService— y no hace falta WorkManager ni el aviso genérico del sondeo de la app.
  static bool instant = false;

  static Future<void> start() async {
    final granted = await DeviceAccess.state(Access.notifications) == AccessState.granted;
    final fcm = granted && FcmPush.supported && await FcmPush.start();
    if (AndroidPush.supported) {
      instant = fcm || (granted && await AndroidPush.wanted() && await AndroidPush.start(api.token ?? ''));
      if (!instant) await AndroidPush.stop();
    } else {
      instant = fcm;
    }
    try {
      await Workmanager().initialize(backgroundDispatcher);
      if (instant) {
        await Workmanager().cancelByUniqueName(task);
        return;
      }
      await Workmanager().registerPeriodicTask(
        task,
        task,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (_) {
      // Sin «Actualización en segundo plano» (o en el simulador) la app sigue avisando mientras está abierta.
    }
  }

  /// Al cambiar de cuenta: la revisión vuelve a empezar desde lo más reciente de la nueva cuenta.
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastNotification);
    await prefs.remove(_lastMessages);
  }

  /// Con la app abierta lo visto ya no debe avisarse después.
  static Future<void> markSeen({int? notificationId, String? messagesAt}) async {
    final prefs = await SharedPreferences.getInstance();
    if (notificationId != null && notificationId > (prefs.getInt(_lastNotification) ?? 0)) {
      await prefs.setInt(_lastNotification, notificationId);
    }
    if (messagesAt != null && messagesAt.compareTo(prefs.getString(_lastMessages) ?? '') > 0) {
      await prefs.setString(_lastMessages, messagesAt);
    }
  }

  static Future<void> check() async {
    const storage = FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock));
    final token = await storage.read(key: 'trevix_token');
    if (token == null || token.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    // Con los avisos push de Firebase activos, Apple ya los entregó: revisarlos aquí los repetiría.
    if (prefs.getBool(FcmPush.activeKey) ?? false) return;
    api.token = token;
    api.background = true;

    final notifications = (await api.get('notifications')).list;
    final lastId = prefs.getInt(_lastNotification);
    final newest = notifications.isEmpty ? 0 : notifications.map((n) => asInt(n['id'])).reduce((a, b) => a > b ? a : b);
    if (lastId != null) {
      final fresh = notifications.where((n) => !asBool(n['read']) && asInt(n['id']) > lastId).take(3).toList().reversed;
      for (final n in fresh) {
        final notice = describe(n);
        if (notice == null) continue;
        await DeviceAccess.notify(1000 + asInt(n['id']) % 100000, notice.$1, notice.$2);
      }
    }
    if (newest > (lastId ?? 0)) await prefs.setInt(_lastNotification, newest);

    final conversations = (await api.get('conversations')).list;
    final lastAt = prefs.getString(_lastMessages);
    var latest = lastAt ?? '';
    for (final c in conversations) {
      final at = asStr(c['last_message_at']);
      if (at.compareTo(latest) > 0) latest = at;
      if (lastAt == null || asInt(c['unread']) == 0 || asBool(c['muted']) || at.compareTo(lastAt) <= 0) continue;
      final user = asMap(c['user']);
      final id = 500000 + asInt(c['id']) % 100000;
      if (asBool(c['private'])) {
        await DeviceAccess.notify(id, 'TREVIX', tr('Mensaje nuevo'));
        continue;
      }
      final group = asStr(asMap(c['group'])['title']);
      final nick = asStr(c['nickname']).trim();
      final title = group.isNotEmpty ? group : (nick.isNotEmpty ? nick : asStr(user['display_name'], tr('Mensaje nuevo')));
      await DeviceAccess.notify(id, title, asStr(c['preview'], tr('Te envió un mensaje.')));
    }
    if (latest.isNotEmpty) await prefs.setString(_lastMessages, latest);
  }

  /// Título y texto de un aviso de respaldo, iguales a los de push. null si ya no tiene sentido avisarlo.
  static (String, String)? describe(Json n) {
    final type = asStr(n['type']);
    if (type == 'live_started' && n.containsKey('live_active') && !asBool(n['live_active'])) return null;
    final actor = asMap(n['actor']);
    final label = asStr(n['label']).trim();
    final who = asStr(actor['display_name']).trim();
    final title = who.isNotEmpty ? who : (label.isNotEmpty ? label : 'TREVIX');
    var text = asStr(n['text']).trim();
    if (text.isNotEmpty) text = text[0].toUpperCase() + text.substring(1);
    final excerpt = asStr(n['excerpt']).trim();
    final body = [text, if (excerpt.isNotEmpty) tr('«{text}»', {'text': excerpt})].where((s) => s.isNotEmpty).join(' ');
    return (title, body);
  }
}

@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await Lang.instance.load();
      await BackgroundNotices.check();
    } catch (_) {}
    return true;
  });
}
