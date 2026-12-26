import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'api.dart';
import 'appearance.dart';
import 'i18n.dart';

/// Traducción automática de los chats al idioma de la app (como si la otra persona escribiera en tu idioma).
/// Solo los mensajes de otras personas que se ven en pantalla; se piden en lote y se guardan en el teléfono.
class ChatTranslation extends ChangeNotifier {
  ChatTranslation._();

  static final instance = ChatTranslation._();

  static const _maxBatch = 25;
  static const _maxStored = 4000;

  /// «idioma:id:edición» → traducción (null = ya estaba en ese idioma o no se traduce).
  final Map<String, String?> _done = {};
  final Map<String, (int, String?)> _queue = {};
  final Set<String> _inFlight = {};
  final Set<String> _skip = {};
  Timer? _flush;
  Timer? _save;
  bool _loaded = false;
  bool _loading = false;
  DateTime? _pausedUntil;

  bool get enabled => Appearance.instance.chatTranslation;

  static final _letters = RegExp(r'\p{L}', unicode: true);
  static final _noise = RegExp(r'(https?://\S+|www\.\S+|[@#][\p{L}\p{N}_.]+)', unicode: true);

  static bool _worth(String text) => _letters.allMatches(text.replaceAll(_noise, ' ')).length >= 2;

  String _key(Message m) => '${Lang.instance.code}:${m.id}:${m.editedAt?.millisecondsSinceEpoch ?? 0}';

  /// Texto a mostrar en la burbuja: la traducción si ya está; si no, el original (y la pide).
  String textFor(Message m) {
    final original = m.text;
    if (!enabled || m.isMine || m.id <= 0 || m.deleted || m.isSystem || original.trim().isEmpty) return original;
    if (!_loaded) {
      unawaited(_load());
      return original;
    }
    final key = _key(m);
    if (_done.containsKey(key)) return _done[key] ?? original;
    if (_skip.contains(key)) return original;
    if (!_worth(original)) {
      _done[key] = null;
      return original;
    }
    if (!_inFlight.contains(key) && !_queue.containsKey(key)) {
      _queue[key] = (m.id, m.cipher != null ? original : null);
      _flush ??= Timer(const Duration(milliseconds: 350), _send);
    }
    return original;
  }

  Future<void> _send() async {
    _flush = null;
    if (_queue.isEmpty || !enabled) return;
    final paused = _pausedUntil;
    if (paused != null && DateTime.now().isBefore(paused)) {
      _flush = Timer(paused.difference(DateTime.now()), _send);
      return;
    }
    final lang = Lang.instance.code;
    final batch = _queue.entries.take(_maxBatch).toList();
    for (final e in batch) {
      _queue.remove(e.key);
      _inFlight.add(e.key);
    }
    try {
      final res = await api.post('messages/translate', {
        'lang': lang,
        'items': [
          for (final e in batch) {'id': e.value.$1, if (e.value.$2 != null) 'text': e.value.$2},
        ],
      });
      final map = res.map['translations'];
      final got = map is Map ? map : const {};
      var changed = false;
      for (final e in batch) {
        final id = '${e.value.$1}';
        if (!got.containsKey(id)) {
          // Sin respuesta (límite de uso o sin acceso): no se vuelve a pedir hasta abrir la app otra vez.
          _skip.add(e.key);
          continue;
        }
        final t = got[id];
        _done[e.key] = t is String && t.trim().isNotEmpty ? t : null;
        if (_done[e.key] != null) changed = true;
      }
      _scheduleSave();
      if (changed) notifyListeners();
    } on ApiException catch (e) {
      if (e.status == 429) _pausedUntil = DateTime.now().add(const Duration(minutes: 5));
      if (e.status != 429 && e.status > 0) _skip.addAll(batch.map((b) => b.key));
    } catch (_) {
      // Sin red: se vuelve a pedir la próxima vez que se vea el mensaje.
    } finally {
      for (final e in batch) {
        _inFlight.remove(e.key);
      }
      if (_queue.isNotEmpty) _flush ??= Timer(const Duration(milliseconds: 600), _send);
    }
  }

  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/chat_translations.json');

  Future<void> _load() async {
    if (_loaded || _loading) return;
    _loading = true;
    try {
      final f = await _file();
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString());
        if (raw is Map) {
          for (final e in raw.entries) {
            _done['${e.key}'] = e.value is String ? e.value as String : null;
          }
        }
      }
    } catch (_) {}
    _loaded = true;
    _loading = false;
    notifyListeners();
  }

  void _scheduleSave() {
    _save?.cancel();
    _save = Timer(const Duration(seconds: 2), () async {
      try {
        while (_done.length > _maxStored) {
          _done.remove(_done.keys.first);
        }
        await (await _file()).writeAsString(jsonEncode(_done));
      } catch (_) {}
    });
  }

  /// Al cerrar sesión o cambiar de cuenta.
  Future<void> wipe() async {
    _done.clear();
    _queue.clear();
    _skip.clear();
    _save?.cancel();
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
