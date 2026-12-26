import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'api.dart';
import 'config.dart';

// ───────────── modelos ─────────────

/// Una opción de personalización (color, tamaño, textura o moño).
class XmasOption {
  const XmasOption(this.key, this.label, {this.hex, this.scale = 1});

  factory XmasOption.fromJson(Json j) => XmasOption(
        asStr(j['key']),
        asStr(j['label']),
        hex: asStrOrNull(j['hex']),
        scale: asDouble(j['scale'], 1),
      );

  final String key;
  final String label;
  final String? hex;
  final double scale;
}

/// Temporada de REGALOS DE NAVIDAD (1 dic → 1 ene, hora de Bogotá por defecto).
class XmasSeason {
  const XmasSeason({
    this.id,
    this.year = 0,
    this.status = 'disabled',
    this.statusLabel = '',
    this.endsAt,
    this.secondsToOpen = 0,
    this.daysRemaining = 0,
    this.canSend = false,
    this.canOpen = false,
    this.prices = const [],
    this.commission = 0,
    this.noteMax = 200,
    this.batchMax = 20,
    this.colors = const [],
    this.sizes = const [],
    this.textures = const [],
    this.bows = const [],
    this.myTreeId,
    this.receivedAt,
  });

  factory XmasSeason.fromJson(Json j) {
    final o = asMap(j['options']);
    return XmasSeason(
      id: asIntOrNull(j['id']),
      year: asInt(j['year']),
      status: asStr(j['status'], 'disabled'),
      statusLabel: asStr(j['status_label']),
      endsAt: asDate(j['ends_at']),
      secondsToOpen: asInt(j['seconds_to_open']),
      daysRemaining: asInt(j['days_remaining']),
      canSend: asBool(j['can_send']),
      canOpen: asBool(j['can_open']),
      prices: asList(j['prices'], Money.fromJson),
      commission: asInt(j['commission']),
      noteMax: asInt(j['note_max'], 200),
      batchMax: asInt(j['batch_max'], 20),
      colors: asList(o['colors'], XmasOption.fromJson),
      sizes: asList(o['sizes'], XmasOption.fromJson),
      textures: asList(o['textures'], XmasOption.fromJson),
      bows: asList(o['bows'], XmasOption.fromJson),
      myTreeId: asIntOrNull(j['my_tree_id']),
      receivedAt: DateTime.now(),
    );
  }

  final int? id;
  final int year;

  /// active · opening · upcoming · disabled
  final String status;
  final String statusLabel;
  final DateTime? endsAt;
  final int secondsToOpen;
  final int daysRemaining;
  final bool canSend;
  final bool canOpen;
  final List<Money> prices;
  final int commission;
  final int noteMax;
  final int batchMax;
  final List<XmasOption> colors;
  final List<XmasOption> sizes;
  final List<XmasOption> textures;
  final List<XmasOption> bows;
  final int? myTreeId;
  final DateTime? receivedAt;

  bool get isActive => status == 'active';
  bool get isOpening => status == 'opening';

  /// Tiempo que falta para abrir los regalos, contado desde que llegó la respuesta (reloj del servidor).
  Duration get remaining {
    if (!isActive) return Duration.zero;
    final since = DateTime.now().difference(receivedAt ?? DateTime.now());
    final left = Duration(seconds: secondsToOpen) - since;
    return left.isNegative ? Duration.zero : left;
  }

  int net(int cents) => cents - Money.commission(cents, commission);
}

/// Un regalo bajo el árbol. Lo secreto (valor, nota, remitente) solo llega cuando el servidor lo permite.
class XmasGift {
  XmasGift({
    required this.id,
    required this.raw,
    this.color = 'rojo',
    this.size = 'mediano',
    this.texture = 'brillante',
    this.bow = 'clasico',
    this.status = 'pending',
    this.mine = false,
    this.sender,
    this.recipient,
    this.note,
    this.price,
    this.commission,
    this.commissionPct = 0,
    this.net,
    this.isDemo = false,
    this.createdAt,
    this.openedAt,
    this.treeId,
    this.statusLabel = '',
  });

  factory XmasGift.fromJson(Json j) => XmasGift(
        id: asInt(j['id']),
        raw: j,
        color: asStr(j['color'], 'rojo'),
        size: asStr(j['size'], 'mediano'),
        texture: asStr(j['texture'], 'brillante'),
        bow: asStr(j['bow'], 'clasico'),
        status: asStr(j['status'], 'pending'),
        mine: asBool(j['mine']),
        sender: j['sender'] is Map ? User.fromJson(asMap(j['sender'])) : null,
        recipient: j['recipient'] is Map ? User.fromJson(asMap(j['recipient'])) : null,
        note: asStrOrNull(j['note']),
        price: Money.maybe(j['price']),
        commission: Money.maybe(j['commission']),
        commissionPct: asInt(j['commission_pct']),
        net: Money.maybe(j['net']),
        isDemo: asBool(j['is_demo']),
        createdAt: asDate(j['created_at']),
        openedAt: asDate(j['opened_at']),
        treeId: asIntOrNull(j['tree_id']),
        statusLabel: asStr(j['status_label']),
      );

  final int id;

  /// JSON tal cual para la escena 3D (color, hex, scale, texture, bow, status).
  final Json raw;
  final String color;
  final String size;
  final String texture;
  final String bow;

  /// pending · opened · refunded
  final String status;
  final bool mine;
  final User? sender;
  final User? recipient;
  final String? note;
  final Money? price;
  final Money? commission;
  final int commissionPct;
  final Money? net;
  final bool isDemo;
  final DateTime? createdAt;
  final DateTime? openedAt;
  final int? treeId;
  final String statusLabel;

  bool get isPending => status == 'pending';
  bool get isOpened => status == 'opened';
}

class XmasStats {
  const XmasStats({this.gifts = 0, this.participants = 0, this.opened = 0, this.pending = 0, this.daysRemaining = 0, this.raised, this.raisedGross});

  factory XmasStats.fromJson(Json j) => XmasStats(
        gifts: asInt(j['gifts']),
        participants: asInt(j['participants']),
        opened: asInt(j['opened']),
        pending: asInt(j['pending']),
        daysRemaining: asInt(j['days_remaining']),
        raised: Money.maybe(j['raised']),
        raisedGross: Money.maybe(j['raised_gross']),
      );

  final int gifts;
  final int participants;
  final int opened;
  final int pending;
  final int daysRemaining;
  final Money? raised;
  final Money? raisedGross;
}

/// Árbol con la temporada, sus cifras y los regalos que se ven en 3D.
class XmasTreeView {
  const XmasTreeView({
    required this.id,
    required this.season,
    required this.stats,
    required this.gifts,
    this.message = '',
    this.coverUrl,
    this.postId,
    this.owner,
    this.isOwner = false,
    this.seasonYear = 0,
    this.isCurrent = true,
    this.webUrl = '',
    this.canSend = false,
  });

  factory XmasTreeView.fromJson(Json j) {
    final t = asMap(j['tree']);
    return XmasTreeView(
      id: asInt(t['id']),
      message: asStr(t['message']),
      coverUrl: asStrOrNull(t['cover_url']),
      postId: asIntOrNull(t['post_id']),
      owner: t['owner'] is Map ? User.fromJson(asMap(t['owner'])) : null,
      isOwner: asBool(t['is_owner']),
      seasonYear: asInt(t['season_year']),
      isCurrent: asBool(t['is_current']),
      webUrl: asStr(t['web_url']),
      season: XmasSeason.fromJson(asMap(j['season'])),
      stats: XmasStats.fromJson(asMap(j['stats'])),
      gifts: asList(j['gifts'], XmasGift.fromJson),
      canSend: asBool(j['can_send']),
    );
  }

  final int id;
  final String message;
  final String? coverUrl;
  final int? postId;
  final User? owner;
  final bool isOwner;
  final int seasonYear;
  final bool isCurrent;
  final String webUrl;
  final XmasSeason season;
  final XmasStats stats;
  final List<XmasGift> gifts;
  final bool canSend;
}

/// Un regalo del carrito antes de confirmar.
class XmasDraft {
  XmasDraft({required this.priceCents, required this.color, required this.size, required this.texture, required this.bow, this.note = ''});

  int priceCents;
  String color;
  String size;
  String texture;
  String bow;
  String note;

  Json toJson() => {'price_cents': priceCents, 'color': color, 'size': size, 'texture': texture, 'bow': bow, 'note': note};
}

class XmasMemory {
  const XmasMemory({required this.treeId, required this.year, this.isCurrent = false, this.message = '', this.coverUrl, this.gifts = 0, this.participants = 0, this.opened = 0, this.pending = 0, this.raised});

  factory XmasMemory.fromJson(Json j) => XmasMemory(
        treeId: asInt(j['tree_id']),
        year: asInt(j['year']),
        isCurrent: asBool(j['is_current']),
        message: asStr(j['message']),
        coverUrl: asStrOrNull(j['cover_url']),
        gifts: asInt(j['gifts']),
        participants: asInt(j['participants']),
        opened: asInt(j['opened']),
        pending: asInt(j['pending']),
        raised: Money.maybe(j['raised']),
      );

  final int treeId;
  final int year;
  final bool isCurrent;
  final String message;
  final String? coverUrl;
  final int gifts;
  final int participants;
  final int opened;
  final int pending;
  final Money? raised;
}

// ───────────── API ─────────────

class XmasApi {
  XmasApi._();

  static XmasSeason? _season;
  static DateTime? _seasonAt;

  /// Temporada (en caché 5 min para el menú de crear y el compositor).
  static Future<XmasSeason> season({bool fresh = false}) async {
    final cached = _season;
    if (!fresh && cached != null && _seasonAt != null && DateTime.now().difference(_seasonAt!) < const Duration(minutes: 5)) return cached;
    final res = await api.get('xmas/season');
    _seasonAt = DateTime.now();
    return _season = XmasSeason.fromJson(res.map);
  }

  /// Temporada en caché sin pedirla (null si aún no se consultó).
  static XmasSeason? get cachedSeason => _season;

  static void forgetSeason() {
    _season = null;
    _seasonAt = null;
  }

  static Future<XmasTreeView> tree(int id) async => XmasTreeView.fromJson((await api.get('xmas/trees/$id')).map);

  static Future<XmasTreeView?> myTree() async {
    final res = await api.get('me/xmas/tree');
    return res.data is Map ? XmasTreeView.fromJson(res.map) : null;
  }

  static Future<XmasTreeView> createTree({required String message, String visibility = 'public', String? coverPath}) async {
    final res = await api.upload('xmas/trees', fields: {'message': message, 'visibility': visibility}, files: [if (coverPath != null) Upload('media', coverPath)]);
    forgetSeason();
    return XmasTreeView.fromJson(res.map);
  }

  /// Deja los regalos. [batchKey] se reutiliza al reintentar para no cobrar dos veces.
  static Future<Json> send(int treeId, List<XmasDraft> items, String batchKey) async {
    final res = await api.post('xmas/trees/$treeId/gifts', {'batch_key': batchKey, 'items': items.map((d) => d.toJson()).toList()});
    return res.map;
  }

  static Future<Json> open(int giftId) async => (await api.post('xmas/gifts/$giftId/open')).map;

  static Future<(List<XmasGift>, int?)> received({int? season, int? before}) async {
    final res = await api.get('me/xmas/received', {if (season != null) 'season': '$season', if (before != null) 'before': '$before'});
    return (res.list.map(XmasGift.fromJson).toList(), asIntOrNull(res.next?['before']));
  }

  static Future<(List<XmasGift>, int?)> sent({int? before}) async {
    final res = await api.get('me/xmas/sent', {if (before != null) 'before': '$before'});
    return (res.list.map(XmasGift.fromJson).toList(), asIntOrNull(res.next?['before']));
  }

  static Future<List<XmasMemory>> memories() async => (await api.get('me/xmas/memories')).list.map(XmasMemory.fromJson).toList();

  static String newBatchKey() {
    final r = math.Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }
}

// ───────────── recursos 3D en el teléfono ─────────────

class XmasOfflineException implements Exception {
  @override
  String toString() => 'Conéctate a internet una vez para descargar el árbol de Navidad.';
}

/// Escena 3D del árbol en `Documents/xmas`: código y librerías (vienen con la app) + modelos GLB
/// (se descargan una sola vez y se reutilizan). Un servidor local en 127.0.0.1 los sirve a la WebView.
class XmasStore {
  XmasStore._();

  static const _bundle = {
    'index.html': 'assets/xmas/index.html',
    'preview.html': 'assets/xmas/preview.html',
    'xmas-scene.js': 'assets/xmas/xmas-scene.js',
    'three.min.js': 'assets/pet_game/three.min.js',
    'GLTFLoader.js': 'assets/pet_game/GLTFLoader.js',
  };

  /// Versión mínima de los modelos (XmasController::ASSET_VERSION).
  static const _assetVersion = 1;

  static HttpServer? _server;
  static Future<int>? _starting;

  static Future<Directory> dir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/xmas');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static bool _bundleChecked = false;

  static Future<void> installBundle() async {
    if (_bundleChecked) return;
    await _installBundle();
    _bundleChecked = true;
  }

  static Future<void> _installBundle() async {
    final d = await dir();
    final verFile = File('${d.path}/bundle.ver');
    const want = AppConfig.version;
    final ok = verFile.existsSync() && (await verFile.readAsString()).trim() == want && _bundle.keys.every((f) => File('${d.path}/$f').existsSync());
    if (ok) return;
    for (final e in _bundle.entries) {
      final data = await rootBundle.load(e.value);
      await File('${d.path}/${e.key}').writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    }
    await verFile.writeAsString(want);
  }

  static Future<List<Json>> _readManifest() async {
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

  static bool _present(Directory d, Json a) {
    final f = File('${d.path}/models/${asStr(a['file'])}');
    return f.existsSync() && f.lengthSync() == asInt(a['bytes']);
  }

  /// ¿Ya están todos los modelos en el teléfono? (para no mostrar la barra de descarga).
  static Future<bool> ready() async {
    final assets = await _readManifest();
    final d = await dir();
    return assets.isNotEmpty && assets.every((a) => _present(d, a));
  }

  /// Descarga los modelos que falten. Con todo descargado no vuelve a pedirlos al servidor.
  static Future<void> ensureModels({void Function(double progress)? onProgress}) async {
    var assets = await _readManifest();
    final d = await dir();
    if (assets.isNotEmpty && assets.every((a) => _present(d, a))) {
      onProgress?.call(1);
      unawaited(_refreshManifest());
      return;
    }
    try {
      assets = await _fetchManifest();
    } catch (_) {
      if (assets.isEmpty) throw XmasOfflineException();
    }
    Directory('${d.path}/models').createSync(recursive: true);
    final todo = assets.where((a) => !_present(d, a)).toList();
    final total = todo.fold<int>(0, (s, a) => s + math.max(1, asInt(a['bytes'])));
    var done = 0;
    for (final a in todo) {
      final dest = File('${d.path}/models/${asStr(a['file'])}');
      final bytes = math.max(1, asInt(a['bytes']));
      try {
        await _download(asStr(a['url']), dest, bytes, (n) => onProgress?.call(((done + n) / total).clamp(0.0, 1.0)));
      } catch (_) {
        throw XmasOfflineException();
      }
      done += bytes;
      onProgress?.call((done / total).clamp(0.0, 1.0));
    }
    final keep = assets.map((a) => asStr(a['file'])).toSet();
    try {
      for (final f in Directory('${d.path}/models').listSync().whereType<File>()) {
        if (!keep.contains(f.uri.pathSegments.last)) f.deleteSync();
      }
    } catch (_) {}
    onProgress?.call(1);
  }

  static Future<List<Json>> _fetchManifest() async {
    final res = await api.get('xmas/assets').timeout(const Duration(seconds: 12));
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

  /// Sirve `Documents/xmas` en 127.0.0.1; si el sistema cerró el socket, levanta otro.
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
          req.response.headers
            ..set(HttpHeaders.contentTypeHeader, _mime(name))
            ..set(HttpHeaders.accessControlAllowOriginHeader, '*')
            ..set(HttpHeaders.cacheControlHeader, name.endsWith('.glb') ? 'public, max-age=86400' : 'no-cache');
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
    return 'application/octet-stream';
  }
}
