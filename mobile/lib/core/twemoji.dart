import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Catálogo de emojis TREVIX: emojis permitidos, categorías y asset local.
class TwemojiCategory {
  const TwemojiCategory({required this.id, required this.icon, required this.label, required this.emojis, required this.codes});

  final String id;
  final String icon;
  final String label;
  final List<String> emojis;
  final List<String> codes;
}

class TwemojiCatalog {
  TwemojiCatalog._();

  static const assetPath = 'assets/emoji/catalog.json';
  static const pngDir = 'assets/emoji/png/';

  static bool _loading = false;
  static bool loaded = false;
  static int count = 0;
  static String unicode = '';
  static List<TwemojiCategory> categories = const [];
  static final Set<String> _codes = {};
  /// Mapa desde clave normalizada (sin FE0F) y clave exacta (con FE0F) al nombre real del PNG.
  static final Map<String, String> _keyToPng = {};
  static final ValueNotifier<bool> ready = ValueNotifier(false);

  /// Base (sin tono, clave normalizada) → variantes por tono 1…5 (índice 0 = amarillo).
  static final Map<String, List<String?>> _toneVariants = {};

  /// Muestras del selector de tono (amarillo + Fitzpatrick 1-2…6).
  static const toneSwatches = ['✋', '✋🏻', '✋🏼', '✋🏽', '✋🏾', '✋🏿'];

  /// Categorías del teclado (los tonos se eligen con el selector, no como categoría aparte).
  static List<TwemojiCategory> get keyboardCategories => categories.where((c) => c.id != 'tones').toList();

  static bool hasTones(String emoji) => _toneVariants.containsKey(codeOf(emoji));

  static String withTone(String emoji, int tone) {
    if (tone <= 0 || tone > 5) return emoji;
    return _toneVariants[codeOf(emoji)]?[tone] ?? emoji;
  }

  static void _indexTones(List<String> toned) {
    _toneVariants.clear();
    for (final e in toned) {
      final tones = <int>{};
      final base = StringBuffer();
      for (final r in e.runes) {
        if (r >= 0x1F3FB && r <= 0x1F3FF) {
          tones.add(r - 0x1F3FB + 1);
        } else {
          base.writeCharCode(r);
        }
      }
      if (tones.length != 1) continue;
      final key = codeOf(base.toString());
      _toneVariants.putIfAbsent(key, () => List<String?>.filled(6, null))[tones.first] = e;
    }
  }

  /// Código de asset (hex en minúsculas unidos por `-`).
  static String codeOf(String emoji, {bool stripFe0f = true}) {
    final out = StringBuffer();
    var first = true;
    for (final r in emoji.runes) {
      if (stripFe0f && r == 0xFE0F) continue;
      if (!first) out.write('-');
      first = false;
      out.write(r.toRadixString(16));
    }
    return out.toString();
  }

  static String? pngAssetForEmoji(String emoji) {
    final exact = codeOf(emoji, stripFe0f: false);
    final hitExact = _keyToPng[exact];
    if (hitExact != null) return '$pngDir$hitExact.png';
    final norm = codeOf(emoji, stripFe0f: true);
    final hitNorm = _keyToPng[norm];
    if (hitNorm != null) return '$pngDir$hitNorm.png';
    return null;
  }

  static bool isAllowed(String emoji) {
    if (!loaded) return true;
    return pngAssetForEmoji(emoji) != null;
  }

  static bool isAllowedCode(String code) => _codes.contains(code);

  /// Quita secuencias de emoji que no pertenecen al catálogo TREVIX.
  static String sanitize(String text, {bool Function(String removed)? onStrip}) {
    if (!loaded || text.isEmpty) return text;
    final re = _emojiRun;
    final buf = StringBuffer();
    var last = 0;
    var stripped = false;
    for (final m in re.allMatches(text)) {
      if (m.start > last) buf.write(text.substring(last, m.start));
      final run = m.group(0)!;
      for (final cluster in _clusters(run)) {
        if (isAllowed(cluster)) {
          buf.write(cluster);
        } else {
          stripped = true;
          onStrip?.call(cluster);
        }
      }
      last = m.end;
    }
    if (last < text.length) buf.write(text.substring(last));
    if (stripped) onStrip?.call('');
    return buf.toString();
  }

  static Iterable<String> _clusters(String run) {
    final out = <String>[];
    var i = 0;
    final units = run;
    while (i < units.length) {
      var matched = false;
      final max = (i + 32).clamp(0, units.length);
      for (var end = max; end > i; end--) {
        final slice = units.substring(i, end);
        if (isAllowed(slice)) {
          out.add(slice);
          i = end;
          matched = true;
          break;
        }
      }
      if (!matched) {
        final c = units.codeUnitAt(i);
        if (c >= 0xD800 && c <= 0xDBFF && i + 1 < units.length) {
          out.add(units.substring(i, i + 2));
          i += 2;
        } else {
          out.add(units[i]);
          i += 1;
        }
      }
    }
    return out;
  }

  static Future<void> ensureLoaded() async {
    if (loaded || _loading) {
      if (_loading) {
        while (_loading) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      }
      return;
    }
    _loading = true;
    try {
      final raw = await rootBundle.loadString(assetPath);
      final json = jsonDecode(raw) as Map<String, dynamic>;
      count = (json['count'] as num?)?.toInt() ?? 0;
      unicode = asStr(json['unicode']);
      final data = (json['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final catsJson = (json['categories'] as List?) ?? const [];
      final cats = <TwemojiCategory>[];
      _codes.clear();
      _keyToPng.clear();
      for (final c in catsJson) {
        final m = (c as Map).cast<String, dynamic>();
        final id = asStr(m['id']);
        final block = (data[id] as Map?)?.cast<String, dynamic>() ?? {};
        final emojis = ((block['e'] as List?) ?? const []).map((e) => '$e').toList();
        final codes = ((block['u'] as List?) ?? const []).map((e) => '$e').toList();
        final n = emojis.length < codes.length ? emojis.length : codes.length;
        final eOut = <String>[];
        final uOut = <String>[];
        for (var i = 0; i < n; i++) {
          final code = codes[i];
          final emoji = emojis[i];
          if (code.isEmpty) continue;
          _codes.add(code);
          _keyToPng[code] = code;
          _keyToPng[codeOf(emoji, stripFe0f: false)] = code;
          _keyToPng[codeOf(emoji, stripFe0f: true)] = code;
          eOut.add(emoji);
          uOut.add(code);
        }
        cats.add(TwemojiCategory(
          id: id,
          icon: asStr(m['icon'], '😀'),
          label: asStr(m['label'], id),
          emojis: eOut,
          codes: uOut,
        ));
      }
      categories = cats;
      _indexTones([for (final c in cats) if (c.id == 'tones') ...c.emojis]);
      loaded = true;
      ready.value = true;
    } catch (e, st) {
      debugPrint('TwemojiCatalog: $e\n$st');
    } finally {
      _loading = false;
    }
  }

  static const keywordsPath = 'assets/emoji/keywords.json';

  /// Código → nombres y palabras clave (es, en, pt) sin tildes (CLDR; ver scripts/build_emoji_keywords.py).
  static Map<String, List<String>>? _keywords;
  static Future<void>? _keywordsLoading;

  static Future<void> _loadKeywords() => _keywordsLoading ??= () async {
        try {
          final raw = jsonDecode(await rootBundle.loadString(keywordsPath));
          if (raw is Map) {
            _keywords = {for (final e in raw.entries) '${e.key}': '${e.value}'.split(' ')};
          }
        } catch (e) {
          debugPrint('TwemojiCatalog keywords: $e');
        }
      }();

  static const _accents = {'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ú': 'u', 'ù': 'u',
    'û': 'u', 'ü': 'u', 'ñ': 'n', 'ç': 'c'};

  static String fold(String s) {
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      b.write(_accents[ch] ?? ch);
    }
    return b.toString();
  }

  /// Busca por nombre o palabra clave en español, inglés o portugués («sonri» → 😀😁😊…), los más parecidos primero.
  static Future<List<String>> search(String query) async {
    await ensureLoaded();
    await _loadKeywords();
    final tokens = fold(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final keywords = _keywords;
    if (tokens.isEmpty || keywords == null) return const [];
    final scored = <(String, int, int)>[];
    var order = 0;
    for (final c in keyboardCategories) {
      for (var i = 0; i < c.emojis.length; i++, order++) {
        final words = keywords[codeOf(c.emojis[i])];
        if (words == null) continue;
        var score = 0;
        for (final t in tokens) {
          var best = 0;
          for (var w = 0; w < words.length && best < 3; w++) {
            final word = words[w];
            if (word == t) {
              best = 3;
            } else if (best < 2 && word.startsWith(t)) {
              best = 2;
            } else if (best < 1 && t.length >= 3 && word.contains(t)) {
              best = 1;
            }
          }
          if (best == 0) {
            score = 0;
            break;
          }
          score += best;
        }
        if (score > 0) scored.add((c.emojis[i], score, order));
      }
    }
    scored.sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3));
    return [for (final s in scored.take(160)) s.$1];
  }

  static String asStr(Object? v, [String fallback = '']) {
    if (v == null) return fallback;
    final s = '$v'.trim();
    return s.isEmpty ? fallback : s;
  }
}

/// Secuencias de emoji (misma idea que emoji_text, para sanitizar sin dependencia circular).
final _emojiRun = RegExp(
  r'(?:[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B00}-\u{2BFF}\u{2190}-\u{21FF}\u{203C}\u{2049}\u{25AA}\u{25AB}\u{25B6}\u{25C0}\u{25FB}-\u{25FE}\u{2934}\u{2935}\u{3030}\u{303D}\u{3297}\u{3299}\u{00A9}\u{00AE}\u{2122}\u{2139}\u{24C2}\u{E0020}-\u{E007F}][\u{FE0F}\u{200D}\u{1F3FB}-\u{1F3FF}\u{20E3}]*|[#*0-9]\u{FE0F}?\u{20E3})+',
  unicode: true,
);

/// Filtro de teclado: solo deja pasar emojis del catálogo TREVIX.
class TrevixEmojiInputFormatter extends TextInputFormatter {
  TrevixEmojiInputFormatter({this.onStripped});

  final VoidCallback? onStripped;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (!TwemojiCatalog.loaded) return newValue;
    if (newValue.text == oldValue.text) return newValue;
    var stripped = false;
    final cleaned = TwemojiCatalog.sanitize(newValue.text, onStrip: (_) => stripped = true);
    if (!stripped || cleaned == newValue.text) return newValue;
    onStripped?.call();
    final delta = newValue.text.length - cleaned.length;
    final base = newValue.selection.baseOffset - delta;
    final extent = newValue.selection.extentOffset - delta;
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection(
        baseOffset: base.clamp(0, cleaned.length),
        extentOffset: extent.clamp(0, cleaned.length),
      ),
      composing: TextRange.empty,
    );
  }
}
