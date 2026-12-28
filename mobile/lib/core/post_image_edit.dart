import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Imagen elegida en el compositor, con sus versiones y la dirección aplicada.
class PostImageEdit {
  PostImageEdit({required this.still, this.gif, bool animated = true, this.turns = 0}) : animated = gif != null && animated;

  factory PostImageEdit.fromPath(String path) =>
      isGif(path) ? PostImageEdit(still: path, gif: path) : PostImageEdit(still: path);

  /// Foto fija. Si es el mismo GIF, se usa su primer fotograma.
  final String still;
  final String? gif;
  bool animated;

  /// Cuartos de vuelta en sentido horario: 0 arriba, 1 derecha, 2 abajo, 3 izquierda.
  int turns;

  bool get canAnimate => gif != null;
  String get source => animated && gif != null ? gif! : still;

  static bool isGif(String path) => path.toLowerCase().endsWith('.gif');

  PostImageEdit copy() => PostImageEdit(still: still, gif: gif, animated: animated, turns: turns);

  /// Archivo final listo para subir.
  Future<String> render({required int maxBytes}) async {
    final src = source;
    if (animated && gif != null) {
      if (turns % 4 == 0) return src;
      final t = turns % 4;
      for (final side in const [0, 360, 260]) {
        final bytes = await Isolate.run(() => rotateGif(File(src).readAsBytesSync(), t, maxSide: side));
        if (bytes != null && bytes.length <= maxBytes) return _write(bytes, 'gif');
      }
      throw StateError('gif');
    }
    if (turns % 4 == 0 && !isGif(src)) return src;
    final frame = await decodeStill(src);
    final t = turns % 4;
    for (final quality in const [90, 78, 65]) {
      final bytes = await Isolate.run(() => encodeStill(frame.rgba, frame.width, frame.height, t, quality: quality));
      if (bytes.length <= maxBytes) return _write(bytes, 'jpg');
    }
    throw StateError('jpg');
  }

  static Future<String> _write(Uint8List bytes, String ext) async {
    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/post_edit_${DateTime.now().microsecondsSinceEpoch}.$ext');
    await out.writeAsBytes(bytes, flush: true);
    return out.path;
  }

  /// Primer fotograma tal como lo muestra el teléfono (respeta la orientación de la cámara).
  static Future<({Uint8List rgba, int width, int height})> decodeStill(String path, {int maxSide = 2048}) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(await File(path).readAsBytes());
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final k = math.min(1.0, maxSide / math.max(descriptor.width, descriptor.height));
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width * k).round()),
        targetHeight: math.max(1, (descriptor.height * k).round()),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
        if (data == null) throw StateError('rgba');
        return (rgba: data.buffer.asUint8List(), width: image.width, height: image.height);
      } finally {
        image.dispose();
      }
    } finally {
      descriptor.dispose();
      buffer.dispose();
    }
  }

  static Uint8List encodeStill(Uint8List rgba, int width, int height, int turns, {int quality = 90}) {
    // JPEG no guarda transparencia: se compone sobre blanco.
    for (var i = 0; i < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a == 255) continue;
      final rest = 255 * (255 - a);
      rgba[i] = (rgba[i] * a + rest) ~/ 255;
      rgba[i + 1] = (rgba[i + 1] * a + rest) ~/ 255;
      rgba[i + 2] = (rgba[i + 2] * a + rest) ~/ 255;
      rgba[i + 3] = 255;
    }
    var image = img.Image.fromBytes(width: width, height: height, bytes: rgba.buffer, bytesOffset: rgba.offsetInBytes, numChannels: 4);
    if (turns % 4 != 0) image = img.copyRotate(image, angle: 90 * (turns % 4));
    return img.encodeJpg(image, quality: quality);
  }

  static Uint8List? rotateGif(Uint8List source, int turns, {int maxSide = 0}) {
    final gif = img.decodeGif(source);
    if (gif == null) return null;
    final encoder = img.GifEncoder(
      repeat: gif.loopCount,
      numColors: 192,
      quantizerType: img.QuantizerType.octree,
      dither: img.DitherKernel.none,
      dispose: 1,
    );
    for (final frame in gif.frames) {
      var out = img.Image.from(frame, noAnimation: true);
      if (out.hasPalette) out = out.convert(numChannels: 4);
      if (maxSide > 0 && math.max(out.width, out.height) > maxSide) {
        final k = maxSide / math.max(out.width, out.height);
        out = img.copyResize(out, width: math.max(1, (out.width * k).round()), height: math.max(1, (out.height * k).round()), interpolation: img.Interpolation.average);
      }
      out = img.copyRotate(out, angle: 90 * (turns % 4));
      encoder.addFrame(out, duration: math.max(2, frame.frameDuration ~/ 10));
    }
    return encoder.finish();
  }
}
