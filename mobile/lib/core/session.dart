import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart' show SimpleKeyPair;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'accounts.dart';
import 'api.dart';
import 'background.dart';
import 'chat_cache.dart';
import 'chat_presence.dart';
import 'chat_translation.dart';
import 'device.dart';
import 'inbox_cache.dart';
import 'feed_cache.dart';
import 'e2ee.dart';
import 'fcm.dart';
import 'i18n.dart';
import 'private_chats.dart';
import 'push.dart';
import 'livekit_incoming.dart';
import 'events.dart';
import 'recent_searches.dart';

enum BootState { loading, failed, ready }

/// Estado global: sesión, cuenta propia, contadores de avisos y configuración del servidor.
class AppState extends ChangeNotifier {
  static const _tokenKey = 'trevix_token';
  static const _introKey = 'trevix_intro_seen';
  static const universeKey = 'trevix_universe_welcome';
  static const _meSnapshotKey = 'trevix_me_snapshot';
  static const _configSnapshotKey = 'trevix_config_snapshot';
  static const _followOnboardingPrefix = 'trevix_follow_onboarding_';
  static String get deviceName => Platform.isIOS ? 'iPhone · App TREVIX' : 'Android · App TREVIX';

  /// Tras registrarse: mostrar la lista de personas para seguir.
  bool needsFollowOnboarding = false;

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  late final AccountStore _accounts = AccountStore(_storage);

  BootState boot = BootState.loading;
  String? bootError;
  bool introSeen = true;

  /// Bienvenida a UNIVERSE 6.0 pendiente para quien ya tenía la app instalada.
  bool universePending = false;

  /// La bienvenida a UNIVERSE 6.0 se abrió otra vez desde Ajustes.
  bool universeReplay = false;
  Me? _me;
  Json config = {};

  Me? get me => _me;

  /// La cuenta activa también trae su idioma (el que eligió en la web o en otro teléfono).
  set me(Me? value) {
    _me = value;
    Lang.instance.account(value?.locale);
  }
  Timer? _poll;

  /// Cuentas con sesión abierta en este teléfono (la activa incluida).
  List<SavedAccount> accounts = [];

  /// Iniciando sesión en otra cuenta sin cerrar la actual («Agregar cuenta»).
  bool addingAccount = false;
  String? _tokenBeforeAdding;

  List<SavedAccount> get otherAccounts => [for (final a in accounts) if (a.id != me?.id) a];

  bool get signedIn => me != null;
  Counts get counts => me?.counts ?? Counts();
  String get announcement => asStr(config['announcement']).trim();
  bool get registrationOpen => config['registration_open'] == null || asBool(config['registration_open']);
  bool get maintenance => asBool(config['maintenance']);
  int get passwordMin => asInt(config['password_min_length'], 8);
  int limit(String key, int fallback) => asInt(asMap(config['limits'])[key], fallback);
  Map<String, String> get countries => asMap(config['countries']).map((k, v) => MapEntry(k, '$v'));
  String countryName(String code) => countries[code] ?? code;

  /// Funciones que el servidor tiene activas (gifs, voice_notes).
  bool feature(String key) => asBool(asMap(config['features'])[key]);

  String get supportUsername => asStr(asMap(config['support'])['username'], 'soport');

  String get supportName => asStr(asMap(config['support'])['name'], 'IX');

  Future<void> start() async {
    boot = BootState.loading;
    bootError = null;
    notifyListeners();
    api.onUnauthorized = _expired;
    try {
      final prefs = await SharedPreferences.getInstance();
      introSeen = prefs.getBool(_introKey) ?? false;
      universePending = await resolveUniverseWelcome(prefs);
      accounts = await _accounts.read();
      final token = await _storage.read(key: _tokenKey);
      if (token != null && token.isNotEmpty) api.token = token;

      try {
        final cfg = (await api.get('app/config')).map;
        config = cfg;
        FcmPush.config = asMap(cfg['push']);
        await _persistConfigSnapshot(cfg);
      } on ApiException catch (e) {
        if (_isOffline(e)) {
          config = await _loadConfigSnapshot() ?? config;
          FcmPush.config = asMap(config['push']);
        }
      }

      if (token != null && token.isNotEmpty) {
        try {
          final data = (await api.get('me')).map;
          me = Me.fromJson(data);
          await _persistMeSnapshot(data);
          await _remember(token);
          await loadFollowOnboardingFlag();
          _startPolling();
        } on ApiException catch (e) {
          if (_isOffline(e)) {
            final snap = await _loadMeSnapshot();
            if (snap != null) {
              me = snap;
              _startPolling();
            } else {
              bootError = errorText(e);
              boot = BootState.failed;
              notifyListeners();
              return;
            }
          } else {
            await _forgetToken(token);
            await _clear();
            await _fallback();
          }
        }
      } else if (accounts.isNotEmpty) {
        await _fallback();
      }
      boot = BootState.ready;
    } catch (e) {
      if (await _bootOfflineFromCache()) return;
      bootError = errorText(e);
      boot = BootState.failed;
    }
    notifyListeners();
  }

  bool _isOffline(Object e) => e is ApiException && e.status == 0;

  /// Entra al inicio con sesión y datos guardados sin Internet.
  Future<bool> _bootOfflineFromCache() async {
    final token = api.token ?? await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return false;
    api.token = token;
    final snap = await _loadMeSnapshot();
    if (snap == null) return false;
    me = snap;
    config = await _loadConfigSnapshot() ?? config;
    FcmPush.config = asMap(config['push']);
    accounts = await _accounts.read();
    _startPolling();
    boot = BootState.ready;
    notifyListeners();
    return true;
  }

  Future<void> finishIntro() async {
    introSeen = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_introKey, true);
  }

  /// Se decide una sola vez por instalación: solo quien ya había pasado la bienvenida inicial recibe la de UNIVERSE.
  static Future<bool> resolveUniverseWelcome(SharedPreferences prefs) async {
    final saved = prefs.getString(universeKey);
    if (saved != null) return saved == 'pending';
    final existing = prefs.getBool(_introKey) ?? false;
    await prefs.setString(universeKey, existing ? 'pending' : 'done');
    return existing;
  }

  Future<void> finishUniverseWelcome() async {
    universePending = false;
    universeReplay = false;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(universeKey, 'done');
  }

  void replayUniverseWelcome() {
    universePending = true;
    universeReplay = true;
    notifyListeners();
  }

  Future<void> replayIntro() async {
    introSeen = false;
    notifyListeners();
  }

  Future<Json> login(String identifier, String password) async {
    final res = await api.post('auth/login', {
      'identifier': identifier,
      'password': password,
      'device_name': deviceName,
      'device_type': Platform.isIOS || Platform.isAndroid ? 'phone' : 'other',
    });
    await _signIn(res.map);
    _unlockChats(password);
    return res.map;
  }

  /// Recupera una cuenta en fase de eliminación que la persona eliminó (dentro de los 30 días) e inicia sesión.
  Future<Json> restoreAccount(String identifier, String password) async {
    final res = await api.post('auth/restore', {
      'identifier': identifier,
      'password': password,
      'device_name': deviceName,
      'device_type': Platform.isIOS || Platform.isAndroid ? 'phone' : 'other',
    });
    await _signIn(res.map);
    _unlockChats(password);
    return res.map;
  }

  /// Los chats se cifran con la contraseña de la cuenta: al entrar quedan listos sin pedir PIN.
  void _unlockChats(String password) {
    final uid = me?.id;
    if (uid == null) return;
    final job = e2ee.unlockWithPassword(uid, password).catchError((_) => false);
    e2ee.unlocking = job;
    unawaited(job);
  }

  /// Inicia sesión con la respuesta de vinculación por QR (`token` + `user`). Si el teléfono que autorizó envió la
  /// clave de los chats (`e2ee_box`), se abre con [linkPair] y los chats quedan desbloqueados sin contraseña.
  Future<void> loginWithLink(Json data, {SimpleKeyPair? linkPair}) async {
    await _signIn(data);
    final uid = me?.id;
    final box = asStr(data['e2ee_box']);
    if (uid == null || linkPair == null || box.isEmpty) return;
    final job = e2ee.openFromLink(uid, box, linkPair).catchError((_) => false);
    e2ee.unlocking = job;
    unawaited(job);
  }

  Future<Json> register(Json fields) async {
    final res = await api.post('auth/register', {...fields, 'terms': true, 'device_name': deviceName});
    await _signIn(res.map);
    final password = fields['password'];
    if (password is String && password.isNotEmpty) _unlockChats(password);
    // _signIn recarga el flag; forzamos true para registro recién hecho.
    final id = me?.id;
    if (id != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_followOnboardingPrefix$id', true);
      needsFollowOnboarding = true;
      notifyListeners();
    }
    return res.map;
  }

  Future<void> loadFollowOnboardingFlag() async {
    final id = me?.id;
    if (id == null) {
      needsFollowOnboarding = false;
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    needsFollowOnboarding = prefs.getBool('$_followOnboardingPrefix$id') ?? false;
  }

  Future<void> clearFollowOnboarding() async {
    final id = me?.id;
    needsFollowOnboarding = false;
    notifyListeners();
    if (id == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_followOnboardingPrefix$id');
  }

  Future<void> _signIn(Json data) async {
    final token = asStr(data['token']);
    final previous = me;
    final next = Me.fromJson(asMap(data['user']));
    if (previous != null && previous.id != next.id) await _leaveAccount();
    // Volver a entrar en una cuenta ya guardada deja su sesión anterior sin uso: se cierra en el servidor.
    final stale = {
      for (final a in accounts)
        if (a.id == next.id) a.token,
      if (previous != null && previous.id == next.id && _tokenBeforeAdding != null) _tokenBeforeAdding!,
    }..remove(token);
    addingAccount = false;
    _tokenBeforeAdding = null;
    api.token = token;
    await _storage.write(key: _tokenKey, value: token);
    me = next;
    await _remember(token);
    await loadFollowOnboardingFlag();
    _startPolling();
    notifyListeners();
    for (final t in stale) {
      api.request('POST', 'auth/logout', body: {}, asToken: t).then<void>((_) {}, onError: (_) {});
    }
  }

  /// Guarda (o actualiza) la cuenta activa en la lista de cuentas del teléfono.
  Future<void> _remember(String token) async {
    final current = me;
    if (current == null) return;
    final list = [SavedAccount.of(current.user, token), ...accounts.where((a) => a.id != current.id)];
    accounts = list.take(AccountStore.max).toList();
    await _accounts.write(accounts);
  }

  Future<void> _forgetToken(String token) async {
    accounts = accounts.where((a) => a.token != token).toList();
    await _accounts.write(accounts);
  }

  /// Lo que es de la cuenta que se deja (cifrado en memoria, búsquedas, avisos) antes de entrar en otra.
  Future<void> _leaveAccount() async {
    _poll?.cancel();
    _poll = null;
    _presence?.cancel();
    _presence = null;
    e2ee.forget();
    privateChats.lock();
    await recentSearches.clear();
    await ChatCache.wipe();
    await InboxCache.clear();
    await ChatTranslation.instance.wipe();
    await BackgroundNotices.reset();
    BackgroundNotices.instant = false;
    await AndroidPush.stop(forget: true);
    await FcmPush.stop();
    LiveKitIncoming.instance.stop();
  }

  /// «Agregar cuenta»: muestra el inicio de sesión sin cerrar la cuenta actual.
  void beginAddAccount() {
    if (me == null || addingAccount) return;
    if (accounts.length >= AccountStore.max) throw ApiException(0, 'limit', tr('Puedes tener hasta {max} cuentas en este teléfono.', {'max': AccountStore.max}));
    pausePolling();
    privateChats.lock();
    _tokenBeforeAdding = api.token;
    api.token = null;
    addingAccount = true;
    notifyListeners();
  }

  void cancelAddAccount() {
    if (!addingAccount) return;
    api.token = _tokenBeforeAdding;
    _tokenBeforeAdding = null;
    addingAccount = false;
    _startPolling();
    notifyListeners();
  }

  /// Cambia a otra cuenta guardada. Si su sesión ya no vale, la quita de la lista y lanza el error.
  Future<void> switchTo(SavedAccount account) async {
    if (account.id == me?.id) return;
    final leaving = api.token;
    if (leaving != null) {
      try {
        await api.request('POST', 'me/presence', body: {'state': 'away'}, asToken: leaving, background: true);
      } catch (_) {}
    }
    final Me next;
    try {
      next = Me.fromJson((await api.request('GET', 'me', asToken: account.token, background: true)).map);
    } on ApiException catch (e) {
      if (e.status == 401 || e.status == 403) {
        await _forgetToken(account.token);
        notifyListeners();
        throw ApiException(e.status, 'expired', tr('La sesión de @{username} se cerró. Agrégala de nuevo con tu contraseña.', {'username': account.username}));
      }
      rethrow;
    }
    await _leaveAccount();
    api.token = account.token;
    await _storage.write(key: _tokenKey, value: account.token);
    me = next;
    await _remember(account.token);
    _startPolling();
    notifyListeners();
  }

  /// Quita una cuenta guardada que no es la activa (y cierra su sesión en el servidor).
  Future<void> removeAccount(SavedAccount account) async {
    if (account.id == me?.id) return logout();
    try {
      await api.request('POST', 'auth/logout', body: {}, asToken: account.token);
    } catch (_) {}
    await _forgetToken(account.token);
    notifyListeners();
  }

  /// Entra en la primera cuenta guardada cuya sesión siga abierta.
  Future<void> _fallback() async {
    for (final a in List.of(accounts)) {
      try {
        final next = Me.fromJson((await api.request('GET', 'me', asToken: a.token, background: true)).map);
        api.token = a.token;
        await _storage.write(key: _tokenKey, value: a.token);
        me = next;
        await _remember(a.token);
        _startPolling();
        return;
      } on ApiException catch (e) {
        if (e.status == 0) return;
        await _forgetToken(a.token);
      }
    }
  }

  Future<void> logout() async {
    final token = api.token;
    try {
      await api.post('auth/logout');
    } catch (_) {}
    if (token != null) await _forgetToken(token);
    final leaving = me?.id;
    if (leaving != null) await FeedCache.clear(leaving);
    await _clear();
    await _fallback();
    notifyListeners();
  }

  /// Sesión cerrada desde el servidor (401, cuenta desactivada o eliminada): pasa a otra cuenta guardada o al inicio de sesión.
  void signedOutRemotely() {
    final token = api.token;
    () async {
      if (token != null) await _forgetToken(token);
      await _clear();
      await _fallback();
      notifyListeners();
    }();
  }

  void _expired() {
    if (me != null && !addingAccount) signedOutRemotely();
  }

  Future<void> _clear() async {
    await _leaveAccount();
    FcmPush.onActivitySync = null;
    api.token = null;
    me = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_meSnapshotKey);
      await prefs.remove(_configSnapshotKey);
    } catch (_) {}
    addingAccount = false;
    _tokenBeforeAdding = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<void> refreshMe() async {
    try {
      final data = (await api.get('me')).map;
      me = Me.fromJson(data);
      await _persistMeSnapshot(data);
      _syncSaved();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistMeSnapshot(Json data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_meSnapshotKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<Me?> _loadMeSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_meSnapshotKey);
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      return Me.fromJson(Map<String, dynamic>.from(json));
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistConfigSnapshot(Json data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_configSnapshotKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<Json?> _loadConfigSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_configSnapshotKey);
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      return Map<String, dynamic>.from(json);
    } catch (_) {
      return null;
    }
  }

  void setMe(Json data) {
    me = Me.fromJson(data);
    _syncSaved();
    notifyListeners();
  }

  /// Nombre, usuario y foto de la cuenta activa al día en la lista de cuentas.
  void _syncSaved() {
    final u = me?.user;
    final token = api.token;
    if (u == null || token == null) return;
    final saved = accounts.where((a) => a.id == u.id).firstOrNull;
    if (saved != null && saved.username == u.username && saved.displayName == u.displayName && saved.avatarUrl == u.avatarUrl) return;
    _remember(token);
  }

  /// Comprueba que el token siga vigente (p. ej. si cerraron la sesión desde otro dispositivo).
  Future<void> verifySession() async {
    if (me == null || addingAccount) return;
    try {
      me = Me.fromJson((await api.get('me')).map);
      _syncSaved();
    } on ApiException catch (e) {
      if (e.status == 401) return;
    } catch (_) {}
  }

  Future<void> refreshCounts({bool fromPush = false}) async {
    if (me == null) return;
    try {
      final before = me!.counts;
      final next = Counts.fromJson((await api.get('me/counts')).map);
      unawaited(FcmPush.badge(next));
      final changed = next != before;
      if (!changed && !fromPush) return;
      if (changed) me!.counts = next;
      if (changed) _alertNew(before, next);
      if (changed || fromPush) {
        activityPulse.value++;
        // Push o contador de mensajes: refrescar chat/bandeja abiertos al instante.
        if (fromPush || next.messages != before.messages) {
          chatPulse.value++;
        }
        notifyListeners();
      }
    } on ApiException catch (e) {
      if (e.status == 401) return;
      if (e.status == 503) unawaited(refreshConfig());
    } catch (_) {}
  }

  /// Relee `app/config` (p. ej. modo mantenimiento) sin cerrar la sesión.
  Future<void> refreshConfig() async {
    try {
      final cfg = (await api.get('app/config')).map;
      if (jsonEncode(cfg) == jsonEncode(config)) return;
      config = cfg;
      FcmPush.config = asMap(cfg['push']);
      await _persistConfigSnapshot(cfg);
      notifyListeners();
    } on ApiException catch (e) {
      if (e.status == 401) return;
    } catch (_) {}
  }

  /// Aviso del sistema cuando llegan mensajes o notificaciones nuevas (si el usuario dio permiso).
  /// En primer plano lo cubre [LiveAlertHost]; aquí solo se notifica con la app en segundo plano
  /// y sin push instantáneo (para no duplicar avisos).
  void _alertNew(Counts before, Counts after) {
    if (BackgroundNotices.instant) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life == null || life == AppLifecycleState.resumed) return;
    if (after.messages > before.messages && messagesSurfaceDepth.value == 0) {
      final delta = after.messages - before.messages;
      DeviceAccess.notify(
        1,
        delta == 1 ? tr('Mensaje nuevo') : tr('Mensajes nuevos'),
        after.messages == 1
            ? tr('Tienes 1 conversación sin leer.')
            : tr('Tienes {n} conversaciones sin leer.', {'n': after.messages}),
      );
    }
    final pending = after.notifications + after.followRequests;
    final beforePending = before.notifications + before.followRequests;
    if (pending > beforePending) {
      final requests = after.followRequests;
      final title = requests > before.followRequests && after.notifications <= before.notifications
          ? tr('Solicitud de seguimiento')
          : 'TREVIX';
      DeviceAccess.notify(
        2,
        title,
        pending == 1 ? tr('Tienes 1 notificación nueva.') : tr('Tienes {n} notificaciones nuevas.', {'n': pending}),
      );
    }
  }

  void setCounts(Json data) {
    if (me == null) return;
    final next = Counts.fromJson(data);
    unawaited(FcmPush.badge(next));
    if (next == me!.counts) return;
    me!.counts = next;
    activityPulse.value++;
    notifyListeners();
  }

  Timer? _presence;
  Future<void> _presenceQueue = Future.value();

  /// Las señales de presencia salen en orden para que una salida no pise la vuelta a la app.
  void _sendPresence(String state) {
    if (me == null || !(me?.setting('show_activity') ?? true)) return;
    if (state == 'online') {
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == AppLifecycleState.paused || life == AppLifecycleState.hidden || life == AppLifecycleState.detached) return;
    }
    final token = api.token;
    _presenceQueue = _presenceQueue.then((_) async {
      if (api.token != token || me == null) return;
      if (state == 'online' && _presence == null) return;
      await api.post('me/presence', {'state': state}).timeout(const Duration(seconds: 10));
    }).catchError((_) {});
  }

  /// Con la app abierta se envía una señal de presencia cada 15 s; el servidor te muestra desconectado a los 40 s.
  void _startPolling() {
    _poll?.cancel();
    _presence?.cancel();
    _presence = Timer.periodic(ChatPresence.heartbeat, (_) => _sendPresence('online'));
    _sendPresence('online');
    LiveKitIncoming.instance.bind(this);
    FcmPush.userId = me?.id;
    if (me != null) {
      unawaited(FcmPush.badge(me!.counts));
      unawaited(FcmPush.sendPendingReplies(openChat: true));
    }
    FcmPush.onActivitySync = () {
      chatPulse.value++;
      if (me != null) refreshCounts(fromPush: true);
    };
    var tick = 0;
    var busy = false;
    // El hosting limita las conexiones nuevas por segundo de toda la plataforma: contadores cada 5 s,
    // sesión cada 30 s y config cada 60 s (en mantenimiento, config en cada vuelta para quitar el aviso).
    _poll = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (busy) return;
      busy = true;
      try {
        tick++;
        final push = BackgroundNotices.instant;
        if (maintenance || tick % (push ? 36 : 24) == 0) await refreshConfig();
        if (maintenance) return;
        if (tick % 6 == 0) await verifySession();
        // Con push activo los avisos llegan solos: contadores cada 15 s.
        if (me != null && (!push || tick % 3 == 0)) await refreshCounts();
      } finally {
        busy = false;
      }
    });
  }

  /// Al salir de la app se avisa al servidor para que deje de mostrarte en línea al momento.
  void pausePolling() {
    _poll?.cancel();
    _poll = null;
    _presence?.cancel();
    _presence = null;
    _sendPresence('away');
  }

  void resumePolling() {
    if (me == null) return;
    verifySession().then((_) {
      if (me != null) refreshCounts();
    });
    _startPolling();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _presence?.cancel();
    _presence = null;
    super.dispose();
  }
}
