import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Consentimiento +18 / explícito por autor: una sola aceptación y se recuerda en el teléfono.
class AdultConsent extends ChangeNotifier {
  AdultConsent._();
  static final AdultConsent instance = AdultConsent._();

  static const _key = 'trevix_adult_ok_authors_v1';
  final Set<int> _ok = {};
  bool _ready = false;

  bool get ready => _ready;

  Future<void> load() async {
    if (_ready) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? const <String>[];
      _ok
        ..clear()
        ..addAll(raw.map(int.tryParse).whereType<int>().where((id) => id > 0));
    } catch (_) {}
    _ready = true;
    notifyListeners();
  }

  bool accepted(int authorId) => authorId > 0 && _ok.contains(authorId);

  Future<void> accept(int authorId) async {
    if (authorId < 1 || _ok.contains(authorId)) return;
    _ok.add(authorId);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _ok.map((e) => '$e').toList());
    } catch (_) {}
  }
}
