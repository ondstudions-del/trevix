import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Primera página del feed guardada por cuenta para mostrarla al instante al abrir la app.
class FeedCache {
  FeedCache._();

  static const _prefix = 'trevix_feed_v1_';

  static Future<List<Map<String, dynamic>>?> load(int userId, String tab) async {
    try {
      final s = (await SharedPreferences.getInstance()).getString('$_prefix${userId}_$tab');
      if (s == null || s.isEmpty) return null;
      final json = jsonDecode(s);
      if (json is! List) return null;
      final out = [for (final e in json) if (e is Map) Map<String, dynamic>.from(e)];
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(int userId, String tab, List<Map<String, dynamic>> raw) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_prefix${userId}_$tab';
      if (raw.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(raw));
      }
    } catch (_) {}
  }

  static Future<void> clear(int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys().where((k) => k.startsWith('$_prefix${userId}_')).toList()) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }
}
