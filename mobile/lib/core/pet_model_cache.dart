import 'dart:async';

import 'pet_assets.dart';
import 'pet_emote_assets.dart';
import 'pet_model_server.dart';

/// URLs GLB ya resueltas (evita recargar el WebView al reabrir el chat).
class PetModelCache {
  PetModelCache._();

  static final Map<String, String> srcByKey = {};
  static bool _assetsWarmed = false;

  static Future<void> warmAssets() async {
    if (_assetsWarmed) return;
    // Pósters + modelos de emotes a la carpeta local (uso posterior sin internet).
    unawaited(PetEmoteAssets.warmAll());
    await PetAssets.ensureLatest();
    await Future.wait([
      resolveUrl('dragon_egg'),
      resolveUrl('baby_dragon'),
    ]);
    // Solo marcar caliente si el bebé ya está (si falta, se reintentará al abrir la ficha).
    if (await PetAssets.localPath('baby_dragon') != null && await PetAssets.localPath('dragon_egg') != null) {
      _assetsWarmed = true;
    }
  }

  static Future<String?> resolveUrl(String key) async {
    // Si el archivo local no está, no reutilizar URL cacheada (falla típica tras eclosionar).
    if (await PetAssets.localPath(key) == null) {
      srcByKey.remove(key);
      await PetAssets.ensureLatest();
      if (await PetAssets.localPath(key) == null) await PetAssets.ensureKey(key);
    }
    final hit = srcByKey[key];
    if (hit != null) return hit;
    final url = await PetModelServer.urlFor(key);
    if (url != null) srcByKey[key] = url;
    return url;
  }

  /// Tras eclosionar: fuerza baby_dragon en disco y limpia la URL en memoria.
  static Future<String?> ensureBabyReady() async {
    srcByKey.remove('baby_dragon');
    await PetAssets.ensureKey('baby_dragon');
    return resolveUrl('baby_dragon');
  }

  static String keyForStage(String stage) => stage == 'baby' ? 'baby_dragon' : 'dragon_egg';

  static Future<String?> resolveEmoteUrl(String emoteKey) async {
    if (emoteKey.isEmpty) return null;
    final cacheKey = 'emote:$emoteKey';
    final hit = srcByKey[cacheKey];
    if (hit != null) return hit;
    await PetEmoteAssets.ensureKey(emoteKey);
    final url = await PetModelServer.urlForEmote(emoteKey);
    if (url != null) srcByKey[cacheKey] = url;
    return url;
  }
}