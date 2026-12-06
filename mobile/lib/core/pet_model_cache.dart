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
    _assetsWarmed = true;
    // Pósters + modelos de emotes a la carpeta local (uso posterior sin internet).
    unawaited(PetEmoteAssets.warmAll());
    await PetAssets.ensureLatest();
    await Future.wait([
      resolveUrl('dragon_egg'),
      resolveUrl('baby_dragon'),
    ]);
  }

  static Future<String?> resolveUrl(String key) async {
    final hit = srcByKey[key];
    if (hit != null) return hit;
    if (await PetAssets.localPath(key) == null) {
      await PetAssets.ensureLatest();
    }
    final url = await PetModelServer.urlFor(key);
    if (url != null) srcByKey[key] = url;
    return url;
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