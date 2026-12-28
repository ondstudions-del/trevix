import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:trevix_video/trevix_video.dart';

/// Convierte el clip de una foto live en un GIF en bucle para las publicaciones.
class LiveGif {
  LiveGif._();

  static const _intervalMs = 100;
  static const _maxMs = 4000;

  /// Ruta del GIF o null si no se pudo crear dentro de [maxBytes].
  static Future<String?> fromClip(String clip, {required int maxBytes}) async {
    final base = await getTemporaryDirectory();
    final dir = await Directory('${base.path}/live_gif_${DateTime.now().microsecondsSinceEpoch}').create(recursive: true);
    try {
      final frames = (await TrevixVideo.frames(clip, dir.path, intervalMs: _intervalMs, maxSide: 480))
          .where((f) => f.ms < _maxMs)
          .map((f) => f.path)
          .toList();
      if (frames.length < 2) return null;
      for (final (side, step) in const [(480, 1), (360, 1), (280, 2)]) {
        try {
          final bytes = await Isolate.run(() => encode(frames, side: side, step: step));
          if (bytes == null || bytes.length > maxBytes) continue;
          final out = File('${base.path}/live_${DateTime.now().microsecondsSinceEpoch}.gif');
          await out.writeAsBytes(bytes, flush: true);
          return out.path;
        } catch (_) {}
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      dir.delete(recursive: true).ignore();
    }
  }

  static Uint8List? encode(List<String> frames, {int side = 480, int step = 1}) {
    final encoder = img.GifEncoder(
      repeat: 0,
      numColors: 192,
      quantizerType: img.QuantizerType.octree,
      dither: img.DitherKernel.none,
      dispose: 1,
    );
    int? width, height;
    var count = 0;
    for (var i = 0; i < frames.length; i += step) {
      var frame = img.decodeJpg(File(frames[i]).readAsBytesSync());
      if (frame == null) continue;
      if (width == null || height == null) {
        final k = math.min(1.0, side / math.max(frame.width, frame.height));
        width = math.max(1, (frame.width * k).round());
        height = math.max(1, (frame.height * k).round());
      }
      if (frame.width != width || frame.height != height) {
        frame = img.copyResize(frame, width: width, height: height, interpolation: img.Interpolation.average);
      }
      encoder.addFrame(frame, duration: (_intervalMs * step) ~/ 10);
      count++;
    }
    return count < 2 ? null : encoder.finish();
  }
}
