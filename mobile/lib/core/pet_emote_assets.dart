import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../models/pet_emote.dart';
import 'api.dart';

/// Catálogo + GLB de emotes en disco del dispositivo (sin re-descargar en cada apertura).
class PetEmoteAssets {
  PetEmoteAssets._();

  static const _prefsCatalogVer = 'pet_emote_catalog_version';
  static const _prefsAssetsVer = 'pet_emote_assets_version';
  static PetEmoteCatalog? _catalog;
  static bool _loadingCatalog = false;
  static final Set<String> _downloading = {};

  static PetEmoteCatalog? get cachedCatalog => _catalog;

  static Future<PetEmoteCatalog> fetchCatalog({bool force = false}) async {
    if (_catalog != null && !force) return _catalog!;
    final disk = await _readCatalogFile();
    if (!force && disk != null) {
      _catalog = disk;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getInt(_prefsCatalogVer) == disk.version) {
        return disk;
      }
    }
    if (_loadingCatalog && _catalog != null) return _catalog!;
    _loadingCatalog = true;
    try {
      final res = await api.get('pet-streak/emotes');
      _catalog = PetEmoteCatalog.fromJson(res.map);
      await _writeCatalogFile(_catalog!);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsCatalogVer, _catalog!.version);
      unawaited(_syncAssetManifest());
      return _catalog!;
    } finally {
      _loadingCatalog = false;
    }
  }

  /// Descarga el GLB a `Documents/pet_emotes/{key}.glb` si aún no está.
  static Future<void> ensureKey(String key) async {
    if (key.isEmpty) return;
    if (await localPath(key) != null) return;
    if (_downloading.contains(key)) return;
    final cat = _catalog ?? await fetchCatalog();
    final item = cat.emotes.where((e) => e.key == key).firstOrNull;
    final url = item?.glbUrl;
    if (url == null || url.isEmpty) return;
    _downloading.add(key);
    try {
      await _downloadFile(url, await _glbFile(key));
    } finally {
      _downloading.remove(key);
    }
  }

  static const _posterVer = 'p3';
  static final Map<String, Future<void>> _posters = {};

  /// Imagen (póster) del emote con fondo temático; se baja sola, sin esperar al GLB.
  static Future<void> ensurePoster(String key) {
    if (key.isEmpty) return Future.value();
    return _posters.putIfAbsent(key, () async {
      try {
        if (await localThumbPath(key) != null && await localBackdropPath(key) != null) return;
        final cat = _catalog ?? await fetchCatalog();
        final url = cat.emotes.where((e) => e.key == key).firstOrNull?.thumbUrl ?? '';
        if (!url.contains('/thumbs/')) return;
        final poster = await _posterFile(key, false);
        if (!poster.existsSync()) await _downloadFile(url, poster);
        final bg = await _posterFile(key, true);
        if (!bg.existsSync()) await _downloadFile(url.replaceFirst('.webp', '.bg.webp'), bg);
      } catch (_) {
      } finally {
        // Si falló, permitir reintentar la próxima vez.
        if (await localThumbPath(key) == null) _posters.remove(key);
      }
    });
  }

  static Future<File> _posterFile(String key, bool backdrop) async =>
      File('${(await _dir()).path}/$key.$_posterVer${backdrop ? '.bg' : ''}.webp');

  static Future<String?> localBackdropPath(String key) async {
    final f = await _posterFile(key, true);
    if (!f.existsSync() || await f.length() < 32) return null;
    return f.path;
  }

  static Future<String?> localPath(String key) async {
    if (key.isEmpty) return null;
    final file = await _glbFile(key);
    if (!file.existsSync()) return null;
    if (await file.length() < 512) return null;
    return file.path;
  }

  static Future<String?> localThumbPath(String key) async {
    final file = await _posterFile(key, false);
    if (!file.existsSync() || await file.length() < 32) return null;
    return file.path;
  }

  static PetEmoteItem? itemForKey(String key) => _catalog?.emotes.where((e) => e.key == key).firstOrNull;

  /// Precarga en segundo plano (cola limitada, solo desde disco/red una vez por archivo).
  static void schedulePrefetch(Iterable<PetEmoteItem> items) {
    for (final e in items) {
      unawaited(ensurePoster(e.key));
      unawaited(ensureKey(e.key));
    }
  }

  static Future<void> _syncAssetManifest() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final res = await api.get('pet-streak/emotes/assets');
      final ver = asInt(res.map['version']);
      if (prefs.getInt(_prefsAssetsVer) == ver) return;
      final assets = res.map['assets'];
      if (assets is! List) return;
      final manifest = <String, dynamic>{'version': ver, 'keys': <String, dynamic>{}};
      for (final raw in assets) {
        if (raw is! Map) continue;
        final j = asMap(Map<String, dynamic>.from(raw));
        final key = asStr(j['key']);
        final url = asStr(j['url']);
        final sha = asStr(j['sha256']);
        if (key.isEmpty || url.isEmpty) continue;
        manifest['keys'][key] = {'url': url, 'sha256': sha};
        // No descargar todos los GLB al abrir el catálogo (ahorra datos, batería y espacio).
      }
      final file = File('${(await _dir()).path}/manifest.json');
      await file.writeAsString(jsonEncode(manifest));
      await prefs.setInt(_prefsAssetsVer, ver);
    } catch (_) {}
  }

  static Future<File> _glbFile(String key) async => File('${(await _dir()).path}/$key.glb');

  static Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/pet_emotes');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<void> _downloadFile(String url, File dest) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) return;
      final bytes = await consolidateHttpClientResponseBytes(res);
      await dest.parent.create(recursive: true);
      await dest.writeAsBytes(bytes, flush: true);
    } finally {
      client.close();
    }
  }

  static Future<PetEmoteCatalog?> _readCatalogFile() async {
    try {
      final file = File('${(await _dir()).path}/catalog.json');
      if (!file.existsSync()) return null;
      final j = jsonDecode(await file.readAsString());
      if (j is! Map) return null;
      return PetEmoteCatalog.fromJson(asMap(Map<String, dynamic>.from(j)));
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeCatalogFile(PetEmoteCatalog cat) async {
    final file = File('${(await _dir()).path}/catalog.json');
    final json = {
      'version': cat.version,
      'staff_unlimited': cat.staffUnlimited,
      'price_cents': cat.priceCents,
      'emotes': cat.emotes
          .map((e) => {
                'key': e.key,
                'name': e.name,
                'pack': e.pack,
                'seasonal': e.seasonal,
                'season_month': e.seasonMonth,
                'price_cents': e.priceCents,
                'free': e.free,
                'owned': e.owned,
                'can_send': e.canSend,
                'glb_url': e.glbUrl,
                'thumb_url': e.thumbUrl,
                'sort_order': e.sortOrder,
              })
          .toList(),
    };
    await file.writeAsString(jsonEncode(json));
  }
}

/// Copia la respuesta HTTP en un único bloque (evita depender del cache manager para GLB).
Future<List<int>> consolidateHttpClientResponseBytes(HttpClientResponse response) async {
  final chunks = <List<int>>[];
  var length = 0;
  await for (final chunk in response) {
    chunks.add(chunk);
    length += chunk.length;
  }
  final out = List<int>.filled(length, 0);
  var offset = 0;
  for (final chunk in chunks) {
    out.setRange(offset, offset + chunk.length, chunk);
    offset += chunk.length;
  }
  return out;
}