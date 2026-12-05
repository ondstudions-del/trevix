import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'api.dart';

/// Descarga y guarda en disco los modelos 3D y el Lottie de la mascota (no van en el APK).
class PetAssets {
  PetAssets._();

  static const _prefsVersion = 'pet_assets_version';
  static bool _busy = false;

  static Future<void> ensureLatest() async {
    if (_busy) return;
    _busy = true;
    try {
      final res = await api.get('pet-streak/assets');
      final version = asInt(res.map['version']);
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getInt(_prefsVersion) == version) {
        final egg = await localPath('dragon_egg');
        final fire = await localPath('streak_fire');
        if (egg != null && fire != null) return;
      }
      final assets = res.map['assets'];
      if (assets is! List) return;
      for (final raw in assets) {
        if (raw is! Map) continue;
        final j = asMap(Map<String, dynamic>.from(raw));
        final key = asStr(j['key']);
        final url = asStr(j['url']);
        if (key.isEmpty || url.isEmpty) continue;
        await _download(key, url);
      }
      await prefs.setInt(_prefsVersion, version);
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  static Future<String?> localPath(String key) async {
    final dir = await _dir();
    final file = switch (key) {
      'dragon_egg' => File('${dir.path}/dragon-egg.glb'),
      'baby_dragon' => File('${dir.path}/baby-dragon.glb'),
      'streak_fire' => File('${dir.path}/streak-fire.json'),
      _ => null,
    };
    if (file == null || !file.existsSync()) return null;
    return file.path;
  }

  static Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/pet_streak');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<void> _download(String key, String url) async {
    final file = await DefaultCacheManager().getSingleFile(url);
    final dest = await localPathForWrite(key);
    if (dest == null) return;
    await file.copy(dest);
  }

  static Future<String?> localPathForWrite(String key) async {
    final dir = await _dir();
    return switch (key) {
      'dragon_egg' => '${dir.path}/dragon-egg.glb',
      'baby_dragon' => '${dir.path}/baby-dragon.glb',
      'streak_fire' => '${dir.path}/streak-fire.json',
      _ => null,
    };
  }
}
