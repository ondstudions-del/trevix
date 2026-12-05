import 'dart:async';
import 'dart:io';

import 'pet_assets.dart';
import 'pet_emote_assets.dart';

/// Sirve los GLB por HTTP local para ModelViewer (file:// falla en Android).
class PetModelServer {
  PetModelServer._();

  static int? _port;
  static Future<void>? _starting;

  static Future<String?> urlFor(String key) async {
    final file = _fileNameForKey(key);
    if (file == null) return null;
    final path = await _localPathForKey(key);
    if (path == null) return null;
    final port = await _ensure();
    if (port == null) return null;
    return 'http://127.0.0.1:$port/$file';
  }

  static Future<String?> urlForEmote(String emoteKey) => urlFor('emote:$emoteKey');

  static String? _fileNameForKey(String key) {
    if (key.startsWith('emote:')) return '${key.substring(6)}.glb';
    return switch (key) {
      'dragon_egg' => 'dragon-egg.glb',
      'baby_dragon' => 'baby-dragon.glb',
      _ => null,
    };
  }

  static Future<String?> _localPathForKey(String key) async {
    if (key.startsWith('emote:')) return PetEmoteAssets.localPath(key.substring(6));
    return PetAssets.localPath(key);
  }

  static Future<int?> _ensure() async {
    if (_port != null) return _port;
    _starting ??= _start();
    await _starting;
    return _port;
  }

  static Future<void> _start() async {
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _port = server.port;
      server.listen((req) async {
        try {
          final name = req.uri.pathSegments.isEmpty ? '' : req.uri.pathSegments.last;
          String? path;
          if (name.endsWith('.glb')) {
            if (name == 'dragon-egg.glb') {
              path = await PetAssets.localPath('dragon_egg');
            } else if (name == 'baby-dragon.glb') {
              path = await PetAssets.localPath('baby_dragon');
            } else {
              final key = name.substring(0, name.length - 4);
              path = await PetEmoteAssets.localPath(key);
            }
          }
          if (path == null || !File(path).existsSync()) {
            req.response.statusCode = 404;
            await req.response.close();
            return;
          }
          final bytes = await File(path).readAsBytes();
          req.response.headers
            ..set(HttpHeaders.contentTypeHeader, 'model/gltf-binary')
            ..set(HttpHeaders.accessControlAllowOriginHeader, '*')
            ..set(HttpHeaders.cacheControlHeader, 'public, max-age=86400');
          req.response.add(bytes);
          await req.response.close();
        } catch (_) {
          try {
            req.response.statusCode = 500;
            await req.response.close();
          } catch (_) {}
        }
      });
    } catch (_) {
      _port = null;
    }
  }
}
