import '../core/api.dart';
import '../core/i18n.dart';
import '../models/models.dart';

/// Traducción del texto de una publicación hecha por IX en el servidor.
class PostTranslation {
  const PostTranslation({required this.body, required this.sourceLang, required this.sameLanguage});

  final String body;
  final String sourceLang;
  final bool sameLanguage;

  /// «Traducido del inglés con IX».
  String get credit => tr('Traducido del {lang} con IX', {'lang': languageName(sourceLang)});
}

const _names = {
  'es': 'español',
  'en': 'inglés',
  'pt': 'portugués',
  'fr': 'francés',
  'it': 'italiano',
  'de': 'alemán',
  'ca': 'catalán',
  'nl': 'neerlandés',
  'ja': 'japonés',
  'ko': 'coreano',
  'zh': 'chino',
  'ar': 'árabe',
  'ru': 'ruso',
};

String languageName(String code) {
  final name = _names[code.toLowerCase()];
  return name == null ? code.toUpperCase() : tr(name);
}

/// Traducciones ya pedidas en esta sesión (por publicación, idioma y texto) para no repetir la llamada.
final _cache = <String, PostTranslation>{};

Future<PostTranslation> translatePost(int postId, String body) async {
  final lang = Lang.instance.code;
  final key = '$postId:$lang:${body.hashCode}';
  final cached = _cache[key];
  if (cached != null) return cached;
  final res = (await api.post('posts/$postId/translation', {'lang': lang})).map;
  final t = PostTranslation(
    body: asStr(res['body']),
    sourceLang: asStr(res['source_lang']),
    sameLanguage: asBool(res['same_language']),
  );
  _cache[key] = t;
  return t;
}
