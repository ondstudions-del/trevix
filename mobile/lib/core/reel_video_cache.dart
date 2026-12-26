import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Caché y precarga de videos de Reels: cola si hay demasiadas descargas, sin perder el siguiente reel.
final class ReelVideoCache {
  ReelVideoCache._();

  static final BaseCacheManager _cache = DefaultCacheManager();
  static final Map<String, Future<FileInfo>> _inflight = {};
  static final Set<String> _cached = {};
  static final List<String> _queue = [];
  static const _maxConcurrent = 3;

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

  /// Descarga en segundo plano; si el cupo está lleno, entra en cola (no se descarta).
  static void prefetchVideo(String? url) {
    if (url == null || url.isEmpty) return;
    if (_cached.contains(url) || _inflight.containsKey(url)) return;
    if (_queue.contains(url)) return;
    if (_inflight.length >= _maxConcurrent) {
      _queue.add(url);
      return;
    }
    _startVideo(url);
  }

  static void prefetchPoster(String? url) {
    if (url == null || url.isEmpty) return;
    if (_cached.contains(url) || _inflight.containsKey(url)) return;
    if (_queue.contains(url)) return;
    // Pósteres no cuentan al cupo de video: son ligeros.
    final job = _cache.downloadFile(url, key: url).then((info) {
      _cached.add(url);
      return info;
    }).whenComplete(() => _inflight.remove(url));
    _inflight[url] = job;
    unawaited(job);
  }

  static void _startVideo(String url) {
    if (_cached.contains(url) || _inflight.containsKey(url)) return;
    final job = _cache.downloadFile(url, key: url).then((info) {
      _cached.add(url);
      return info;
    }).whenComplete(() {
      _inflight.remove(url);
      _drain();
    });
    _inflight[url] = job;
    unawaited(job);
  }

  static void _drain() {
    while (_inflight.length < _maxConcurrent && _queue.isNotEmpty) {
      final next = _queue.removeAt(0);
      if (_cached.contains(next) || _inflight.containsKey(next)) continue;
      _startVideo(next);
    }
  }
}
