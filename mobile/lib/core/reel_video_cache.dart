import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'network.dart';

/// Caché y precarga de videos de Reels: solo los siguientes reels y reutilizando lo ya descargado.
final class ReelVideoCache {
  ReelVideoCache._();

  static final BaseCacheManager _cache = DefaultCacheManager();
  static final Map<String, Future<File?>> _inflight = {};
  static final Set<String> _posters = {};
  static final Set<String> _cached = {};
  static final List<String> _queue = [];
  static const _maxConcurrent = 1;
  static const _maxQueue = 2;

  /// Archivo local listo para reproducir, si ya está en caché.
  static Future<File?> localFile(String url) async {
    if (url.isEmpty) return null;
    try {
      final hit = await _cache.getFileFromCache(url);
      if (hit != null && hit.validTill.isAfter(DateTime.now())) {
        _cached.add(url);
        return hit.file;
      }
    } catch (_) {}
    return null;
  }

  /// Descarga en curso de ese video, para no pedirlo dos veces.
  static Future<File?>? pending(String url) => _inflight[url];

  /// Sustituye la cola por los próximos reels y descarta los que quedaron atrás.
  static void prefetchNext(Iterable<String?> urls) {
    _queue.clear();
    if (DataSaver.instance.active) return;
    for (final url in urls) {
      if (url == null || url.isEmpty) continue;
      if (_cached.contains(url) || _inflight.containsKey(url) || _queue.contains(url)) continue;
      if (_queue.length >= _maxQueue) break;
      _queue.add(url);
    }
    _drain();
  }

  /// Quita de la cola un video que ya se va a reproducir por streaming.
  static void skip(String url) => _queue.remove(url);

  static void prefetchPoster(String? url) {
    if (url == null || url.isEmpty) return;
    if (_cached.contains(url) || !_posters.add(url)) return;
    unawaited(_fetch(url).whenComplete(() => _posters.remove(url)));
  }

  static Future<File?> _fetch(String url) async {
    final hit = await localFile(url);
    if (hit != null) return hit;
    try {
      final info = await _cache.downloadFile(url, key: url);
      _cached.add(url);
      return info.file;
    } catch (_) {
      return null;
    }
  }

  static void _drain() {
    while (_inflight.length < _maxConcurrent && _queue.isNotEmpty) {
      final next = _queue.removeAt(0);
      if (_cached.contains(next) || _inflight.containsKey(next)) continue;
      _inflight[next] = _fetch(next).whenComplete(() {
        _inflight.remove(next);
        _drain();
      });
    }
  }
}
