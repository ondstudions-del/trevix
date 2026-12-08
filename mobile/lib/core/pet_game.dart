import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'api.dart';
import 'config.dart';

/// Nivel del dragón (por puntos acumulados).
class PetGameLevel {
  const PetGameLevel(this.level, this.name, this.min);
  final int level;
  final String name;
  final int min;

  static const defaults = [
    PetGameLevel(1, 'Dragón principiante', 0),
    PetGameLevel(2, 'Dragón aprendiz', 1500),
    PetGameLevel(3, 'Dragón explorador', 5000),
    PetGameLevel(4, 'Dragón aventurero', 12000),
    PetGameLevel(5, 'Dragón experto', 25000),
    PetGameLevel(6, 'Dragón legendario', 50000),
  ];
}

/// Perfil de THE BATTLE DRAGONS: puntos acumulados, nivel y récords.
class PetGameProfile {
  const PetGameProfile({
    this.totalPoints = 0,
    this.totalCoins = 0,
    this.totalEnemies = 0,
    this.bestScore = 0,
    this.bestDistance = 0,
    this.gamesPlayed = 0,
    this.levels = PetGameLevel.defaults,
  });

  final int totalPoints;
  final int totalCoins;
  final int totalEnemies;
  final int bestScore;
  final int bestDistance;
  final int gamesPlayed;
  final List<PetGameLevel> levels;

  PetGameLevel get current {
    var cur = levels.first;
    for (final l in levels) {
      if (totalPoints >= l.min) cur = l;
    }
    return cur;
  }

  PetGameLevel? get next {
    for (final l in levels) {
      if (l.min > totalPoints) return l;
    }
    return null;
  }

  int get level => current.level;
  String get levelName => current.name;

  /// 0..1 hacia el siguiente nivel (1 si es el último).
  double get progress {
    final n = next;
    if (n == null) return 1;
    final span = math.max(1, n.min - current.min);
    return ((totalPoints - current.min) / span).clamp(0.0, 1.0);
  }

  PetGameProfile copyWith({int? totalPoints, int? totalCoins, int? totalEnemies, int? bestScore, int? bestDistance, int? gamesPlayed}) => PetGameProfile(
        totalPoints: totalPoints ?? this.totalPoints,
        totalCoins: totalCoins ?? this.totalCoins,
        totalEnemies: totalEnemies ?? this.totalEnemies,
        bestScore: bestScore ?? this.bestScore,
        bestDistance: bestDistance ?? this.bestDistance,
        gamesPlayed: gamesPlayed ?? this.gamesPlayed,
        levels: levels,
      );

  factory PetGameProfile.fromJson(Map<String, dynamic> j) {
    final raw = j['levels'];
    final levels = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => PetGameLevel(asInt(e['level']), asStr(e['name']), asInt(e['min'])))
            .toList()
        : <PetGameLevel>[];
    return PetGameProfile(
      totalPoints: asInt(j['total_points']),
      totalCoins: asInt(j['total_coins']),
      totalEnemies: asInt(j['total_enemies']),
      bestScore: asInt(j['best_score']),
      bestDistance: asInt(j['best_distance']),
      gamesPlayed: asInt(j['games_played']),
      levels: levels.length >= 2 ? levels : PetGameLevel.defaults,
    );
  }

  Map<String, dynamic> toJson() => {
        'total_points': totalPoints,
        'total_coins': totalCoins,
        'total_enemies': totalEnemies,
        'best_score': bestScore,
        'best_distance': bestDistance,
        'games_played': gamesPlayed,
        'levels': levels.map((l) => {'level': l.level, 'name': l.name, 'min': l.min}).toList(),
      };
}

/// Resultado de una partida (también se guarda en cola si no hay conexión).
class PetGameRun {
  PetGameRun({
    required this.runId,
    required this.score,
    required this.coins,
    required this.distance,
    required this.enemies,
    required this.duration,
  });

  final String runId;
  final int score;
  final int coins;
  final int distance;
  final int enemies;
  final int duration;

  Map<String, dynamic> toJson() => {
        'run_id': runId,
        'score': score,
        'coins': coins,
        'distance': distance,
        'enemies': enemies,
        'duration': duration,
      };

  factory PetGameRun.fromJson(Map<String, dynamic> j) => PetGameRun(
        runId: asStr(j['run_id']),
        score: asInt(j['score']),
        coins: asInt(j['coins']),
        distance: asInt(j['distance']),
        enemies: asInt(j['enemies']),
        duration: asInt(j['duration']),
      );

  static String newId() {
    final r = math.Random.secure();
    final tail = List.generate(8, (_) => r.nextInt(36).toRadixString(36)).join();
    return '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}$tail';
  }
}

class PetGameOfflineException implements Exception {
  @override
  String toString() => 'Conéctate a internet una vez para descargar los recursos del juego.';
}

/// Recursos de THE BATTLE DRAGONS en una carpeta del teléfono (`Documents/pet_game`):
/// código del juego y librerías (vienen con la app) + modelos 3D (se descargan una vez).
/// Después se juega sin conexión; el servidor local solo sirve esa carpeta a la WebView.
class PetGameStore {
  PetGameStore._();

  static const _bundleFiles = ['index.html', 'game.js', 'three.min.js', 'GLTFLoader.js', 'SkeletonUtils.js'];
  /// Versión mínima de los modelos que necesita este `game.js` (PetGameService::ASSET_VERSION).
  static const _assetVersion = 2;
  static const _prefsProfile = 'pet_game_profile';
  static const _prefsPending = 'pet_game_pending_runs';

  static HttpServer? _server;
  static Future<int>? _starting;

  static Future<Directory> dir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/pet_game');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  // ───────────── instalación local ─────────────

  /// Copia el código del juego a la carpeta local (se reescribe al actualizar la app).
  static Future<void> installBundle() async {
    final d = await dir();
    final verFile = File('${d.path}/bundle.ver');
    final want = AppConfig.version;
    final ok = verFile.existsSync() && (await verFile.readAsString()).trim() == want && _bundleFiles.every((f) => File('${d.path}/$f').existsSync());
    if (ok) return;
    for (final f in _bundleFiles) {
      final data = await rootBundle.load('assets/pet_game/$f');
      await File('${d.path}/$f').writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    }
    await verFile.writeAsString(want);
  }

  static Future<List<Map<String, dynamic>>> _readManifest() async {
    try {
      final f = File('${(await dir()).path}/manifest.json');
      if (!f.existsSync()) return [];
      final j = jsonDecode(await f.readAsString());
      if (j is! Map || j['assets'] is! List || asInt(j['version']) < _assetVersion) return [];
      return (j['assets'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<bool> _allPresent(List<Map<String, dynamic>> assets) async {
    if (assets.isEmpty) return false;
    final d = await dir();
    for (final a in assets) {
      final f = File('${d.path}/models/${asStr(a['file'])}');
      if (!f.existsSync() || f.lengthSync() != asInt(a['bytes'])) return false;
    }
    return true;
  }

  /// Descarga los modelos 3D que falten. Con todo ya descargado funciona sin internet.
  static Future<void> ensureModels({void Function(double progress)? onProgress}) async {
    var assets = await _readManifest();
    if (await _allPresent(assets)) {
      onProgress?.call(1);
      unawaited(_refreshManifest());
      return;
    }
    try {
      assets = await _fetchManifest();
    } catch (_) {
      if (assets.isEmpty) throw PetGameOfflineException();
    }
    final d = await dir();
    Directory('${d.path}/models').createSync(recursive: true);
    final todo = assets.where((a) {
      final f = File('${d.path}/models/${asStr(a['file'])}');
      return !f.existsSync() || f.lengthSync() != asInt(a['bytes']);
    }).toList();
    final total = todo.fold<int>(0, (s, a) => s + math.max(1, asInt(a['bytes'])));
    var done = 0;
    for (final a in todo) {
      final dest = File('${d.path}/models/${asStr(a['file'])}');
      final bytes = math.max(1, asInt(a['bytes']));
      try {
        await _download(asStr(a['url']), dest, bytes, (n) => onProgress?.call(((done + n) / total).clamp(0.0, 1.0)));
      } catch (_) {
        throw PetGameOfflineException();
      }
      done += bytes;
      onProgress?.call((done / total).clamp(0.0, 1.0));
    }
    _prune(assets, d);
    onProgress?.call(1);
  }

  /// Borra modelos de versiones anteriores que ya no están en el manifiesto.
  static void _prune(List<Map<String, dynamic>> assets, Directory d) {
    final keep = assets.map((a) => asStr(a['file'])).toSet();
    try {
      for (final f in Directory('${d.path}/models').listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (!keep.contains(name)) f.deleteSync();
      }
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> _fetchManifest() async {
    final res = await api.get('pet-game/assets').timeout(const Duration(seconds: 12));
    final list = res.map['assets'];
    if (list is! List) throw StateError('manifest');
    final assets = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    await File('${(await dir()).path}/manifest.json').writeAsString(jsonEncode({'version': res.map['version'], 'assets': assets}));
    return assets;
  }

  static Future<void> _refreshManifest() async {
    try {
      await _fetchManifest();
    } catch (_) {}
  }

  static Future<void> _download(String url, File dest, int expected, void Function(int) onBytes) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final tmp = File('${dest.path}.part');
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final sink = tmp.openWrite();
      var n = 0;
      await for (final chunk in res) {
        sink.add(chunk);
        n += chunk.length;
        onBytes(n);
      }
      await sink.flush();
      await sink.close();
      if (expected > 1 && tmp.lengthSync() != expected) throw HttpException('tamaño');
      if (dest.existsSync()) dest.deleteSync();
      await tmp.rename(dest.path);
    } finally {
      client.close();
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
    }
  }

  // ───────────── servidor local ─────────────

  /// Sirve `Documents/pet_game` en 127.0.0.1 (la WebView no puede leer file:// de forma fiable).
  /// El sistema puede cerrar el socket con la app en segundo plano: se comprueba que responda y, si no, se levanta otro.
  static Future<int> serverPort({bool fresh = false}) async {
    final current = _server;
    if (current != null) {
      if (!fresh && await _alive(current.port)) return current.port;
      _server = null;
      try {
        await current.close(force: true);
      } catch (_) {}
    }
    return _starting ??= _startServer().whenComplete(() => _starting = null);
  }

  static Future<bool> _alive(int port) async {
    final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 800);
    try {
      final req = await client.getUrl(Uri.parse('http://127.0.0.1:$port/index.html')).timeout(const Duration(seconds: 1));
      final res = await req.close().timeout(const Duration(seconds: 1));
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  static Future<int> _startServer() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    final root = (await dir()).path;
    server.listen(
      (req) async {
        try {
          var path = req.uri.path;
          if (path == '/' || path.isEmpty) path = '/index.html';
          final segs = path.split('/').where((s) => s.isNotEmpty && s != '..' && s != '.').toList();
          final file = File('$root/${segs.join('/')}');
          if (segs.isEmpty || !file.existsSync()) {
            req.response.statusCode = 404;
            await req.response.close();
            return;
          }
          final name = segs.last;
          final model = name.endsWith('.glb');
          req.response.headers
            ..set(HttpHeaders.contentTypeHeader, _mime(name))
            ..set(HttpHeaders.accessControlAllowOriginHeader, '*')
            ..set(HttpHeaders.cacheControlHeader, model ? 'public, max-age=86400' : 'no-cache');
          await req.response.addStream(file.openRead());
          await req.response.close();
        } catch (_) {
          try {
            req.response.statusCode = 500;
            await req.response.close();
          } catch (_) {}
        }
      },
      onError: (_) {
        if (identical(_server, server)) _server = null;
      },
      onDone: () {
        if (identical(_server, server)) _server = null;
      },
    );
    return server.port;
  }

  static String _mime(String name) {
    if (name.endsWith('.html')) return 'text/html; charset=utf-8';
    if (name.endsWith('.js')) return 'application/javascript; charset=utf-8';
    if (name.endsWith('.glb')) return 'model/gltf-binary';
    if (name.endsWith('.json')) return 'application/json';
    if (name.endsWith('.png')) return 'image/png';
    return 'application/octet-stream';
  }

  // ───────────── perfil y partidas ─────────────

  static Future<PetGameProfile?> cachedProfile() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_prefsProfile);
      if (s == null) return null;
      final j = jsonDecode(s);
      return j is Map ? PetGameProfile.fromJson(Map<String, dynamic>.from(j)) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveProfile(PetGameProfile p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsProfile, jsonEncode(p.toJson()));
  }

  /// Perfil guardado en el teléfono; se actualiza desde el servidor si hay conexión.
  static Future<PetGameProfile> loadProfile() async {
    final cached = await cachedProfile();
    await flushPending();
    try {
      final res = await api.get('pet-game').timeout(const Duration(seconds: 8));
      final p = PetGameProfile.fromJson(asMap(res.map['profile']));
      await _saveProfile(p);
      return p;
    } catch (_) {
      return cached ?? const PetGameProfile();
    }
  }

  static Future<List<PetGameRun>> _pending() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_prefsPending);
      if (s == null) return [];
      final j = jsonDecode(s);
      if (j is! List) return [];
      return j.whereType<Map>().map((e) => PetGameRun.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _savePending(List<PetGameRun> runs) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_prefsPending, jsonEncode(runs.map((r) => r.toJson()).toList()));
  }

  static Future<bool> hasPending() async => (await _pending()).isNotEmpty;

  /// Envía las partidas jugadas sin conexión.
  static Future<void> flushPending() async {
    var runs = await _pending();
    if (runs.isEmpty) return;
    final remaining = <PetGameRun>[];
    for (final r in runs) {
      try {
        final res = await api.post('pet-game/runs', r.toJson()).timeout(const Duration(seconds: 10));
        await _saveProfile(PetGameProfile.fromJson(asMap(res.map['profile'])));
      } on ApiException catch (e) {
        if (e.status >= 500 || e.status == 0 || e.status == 401 || e.status == 429 || e.status == 408) remaining.add(r);
      } catch (_) {
        remaining.add(r);
      }
    }
    runs = remaining;
    await _savePending(runs);
  }

  /// Guarda la partida: la envía al servidor o la deja en cola y actualiza el perfil local.
  static Future<PetGameProfile> submitRun(PetGameRun run) async {
    final base = (await cachedProfile()) ?? const PetGameProfile();
    final local = base.copyWith(
      totalPoints: base.totalPoints + run.score,
      totalCoins: base.totalCoins + run.coins,
      totalEnemies: base.totalEnemies + run.enemies,
      bestScore: math.max(base.bestScore, run.score),
      bestDistance: math.max(base.bestDistance, run.distance),
      gamesPlayed: base.gamesPlayed + 1,
    );
    try {
      final res = await api.post('pet-game/runs', run.toJson()).timeout(const Duration(seconds: 10));
      final p = PetGameProfile.fromJson(asMap(res.map['profile']));
      await _saveProfile(p);
      return p;
    } on ApiException catch (e) {
      if (e.status >= 400 && e.status < 500 && e.status != 401 && e.status != 429 && e.status != 408) return base;
    } catch (_) {}
    final q = await _pending()
      ..add(run);
    await _savePending(q);
    await _saveProfile(local);
    return local;
  }
}
