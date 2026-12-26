import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/en.dart' as en_l10n;
import '../l10n/pt.dart' as pt_l10n;

/// Idioma de la app. Los textos se escriben en español en el código y [tr] los busca en el
/// diccionario del idioma activo (`lib/l10n/`). Orden: el elegido en este teléfono, el de la
/// cuenta (el mismo que en la web) y el del sistema.
class Lang extends ChangeNotifier {
  Lang._();

  static final instance = Lang._();

  static const _key = 'trevix_locale';
  static const codes = ['es', 'en', 'pt'];
  static const names = {'es': 'Español', 'en': 'English', 'pt': 'Português'};

  /// null = el del sistema.
  String? choice;
  String? _account;
  String code = 'es';

  bool get en => code == 'en';
  bool get pt => code == 'pt';
  bool get isDefault => code == 'es';
  Locale get locale => Locale(code);

  /// Idioma del sistema si está soportado (`pt-BR` → `pt`); si no, español.
  static String get system {
    final raw = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return codes.contains(raw) ? raw : 'es';
  }

  Future<void> load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    choice = codes.contains(saved) ? saved : null;
    code = _resolve();
  }

  String _resolve() => choice ?? _account ?? system;

  void _update() {
    final next = _resolve();
    if (next == code) return;
    code = next;
    notifyListeners();
  }

  /// Elegido en Ajustes (null vuelve al del sistema).
  Future<void> set(String? c) async {
    choice = codes.contains(c) ? c : null;
    final p = await SharedPreferences.getInstance();
    choice == null ? await p.remove(_key) : await p.setString(_key, choice!);
    if (choice != null) _account = choice;
    _update();
  }

  /// Idioma guardado en la cuenta que acaba de entrar (solo cuenta si este teléfono no tiene uno elegido).
  void account(String? c) {
    _account = codes.contains(c) ? c : null;
    _update();
  }

  void systemChanged() => _update();

  /// Diccionario del idioma activo (vacío = español, las claves del código).
  Map<String, String> get dictionary {
    switch (code) {
      case 'en':
        return en_l10n.en;
      case 'pt':
        return pt_l10n.pt;
      default:
        return const {};
    }
  }
}

/// Texto en el idioma de la app. [es] es el texto en español (y la clave del diccionario); `{nombre}` se reemplaza
/// con [args]: `tr('Hola, {name}', {'name': u.displayName})`.
String tr(String es, [Map<String, Object?> args = const {}]) {
  final dict = Lang.instance.dictionary;
  var s = dict.isEmpty ? es : (dict[es] ?? es);
  args.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
  return s;
}
