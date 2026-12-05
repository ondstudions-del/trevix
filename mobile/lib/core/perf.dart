import 'package:flutter/painting.dart';

/// Límites de memoria para imágenes en red: menos RAM y scroll más fluido sin cambiar el diseño.
void installImageCacheTuning() {
  final cache = PaintingBinding.instance.imageCache;
  cache.maximumSize = 180;
  cache.maximumSizeBytes = 96 * 1024 * 1024;
}

/// Píxeles de decodificación en memoria para un lado lógico (`width` / `height` del widget).
int? memCachePixels(double? logical, double devicePixelRatio) {
  if (logical == null || !logical.isFinite || logical <= 0) return null;
  return (logical * devicePixelRatio).round().clamp(48, 2048);
}