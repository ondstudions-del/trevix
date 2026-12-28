import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'i18n.dart';
import 'post_image_edit.dart';

bool _looksLikeGif(XFile? file) {
  if (file == null) return false;
  final mime = (file.mimeType ?? '').toLowerCase();
  final path = file.path.toLowerCase();
  final name = file.name.toLowerCase();
  return mime.contains('gif') || path.endsWith('.gif') || name.endsWith('.gif');
}

/// Galería sin recomprimir (mantiene GIF animado); cámara con JPEG optimizado.
/// No pasar imageQuality/maxWidth en galería: en iOS convierte a JPEG y congela el GIF.
Future<XFile?> pickProfileImage(
  ImageSource source, {
  required double maxWidthCamera,
}) {
  final picker = ImagePicker();
  if (source == ImageSource.gallery) {
    return picker.pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: true,
    );
  }
  return picker.pickImage(
    source: source,
    imageQuality: 92,
    maxWidth: maxWidthCamera,
  );
}

String _profileImageFilename(XFile file) {
  if (file.name.isNotEmpty) {
    final name = file.name.toLowerCase();
    if (name.endsWith('.gif') || name.endsWith('.png') || name.endsWith('.webp') || name.endsWith('.jpg') || name.endsWith('.jpeg')) {
      return file.name;
    }
  }
  final mime = (file.mimeType ?? '').toLowerCase();
  final path = file.path.toLowerCase();
  if (mime.contains('gif') || path.endsWith('.gif')) return 'photo.gif';
  if (mime.contains('png') || path.endsWith('.png')) return 'photo.png';
  if (mime.contains('webp') || path.endsWith('.webp')) return 'photo.webp';
  return 'photo.jpg';
}

/// Lee la imagen y construye el multipart (iOS a veces devuelve rutas vacías o efímeras).
Future<Upload> profileImageUpload(String field, XFile file) async {
  Uint8List bytes;
  try {
    final path = file.path;
    if (path.isNotEmpty && await File(path).exists()) {
      bytes = await File(path).readAsBytes();
    } else {
      bytes = await file.readAsBytes();
    }
  } catch (_) {
    bytes = await file.readAsBytes();
  }
  if (bytes.isEmpty) {
    throw ApiException(0, 'empty_file', tr('No se pudo leer la imagen. Prueba otra foto.'));
  }
  // Cabecera GIF: si el picker perdió la extensión, forzar .gif para que el servidor no lo congele a WebP.
  var filename = _profileImageFilename(file);
  if (!filename.toLowerCase().endsWith('.gif') && bytes.length >= 6) {
    final head = String.fromCharCodes(bytes.take(6));
    if (head.startsWith('GIF8')) filename = 'photo.gif';
  }
  return Upload(field, file.path, filename: filename, bytes: bytes);
}

/// Sufijo al reutilizar una URL de foto de perfil (portada desde avatar, etc.).
String profileImageFileSuffix({required String url, String? contentType}) {
  final ct = (contentType ?? '').toLowerCase();
  if (ct.contains('gif')) return '.gif';
  if (ct.contains('webp')) return '.webp';
  if (ct.contains('png')) return '.png';
  if (ct.contains('jpeg') || ct.contains('jpg')) return '.jpg';
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
  if (path.endsWith('.gif')) return '.gif';
  if (path.endsWith('.webp')) return '.webp';
  if (path.endsWith('.png')) return '.png';
  return '.jpg';
}

/// true si la URL o el archivo parece un GIF animado.
bool isAnimatedImageUrl(String? url) {
  if (url == null || url.isEmpty) return false;
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return path.contains('.gif');
}

bool isGifFile(XFile? file) => _looksLikeGif(file);

/// Foto o portada de grupos y comunidades: los GIF conservan su animación y las demás fotos se reducen.
Future<XFile?> pickGalleryImageKeepingGif({required int maxSide, required int maxBytes}) async {
  final file = await pickProfileImage(ImageSource.gallery, maxWidthCamera: maxSide.toDouble());
  if (file == null) return null;
  return prepareGalleryImage(file, maxSide: maxSide, maxBytes: maxBytes);
}

@visibleForTesting
Future<XFile> prepareGalleryImage(XFile file, {required int maxSide, required int maxBytes}) async {
  final source = File(file.path);
  final raf = await source.open();
  final Uint8List head;
  final int length;
  try {
    length = await raf.length();
    head = await raf.read(12);
  } finally {
    await raf.close();
  }
  final ascii = String.fromCharCodes(head);
  if (ascii.startsWith('GIF8')) {
    if (length > maxBytes) {
      throw ApiException(0, 'file_too_large', tr('El GIF pesa más de {n} MB. Elige uno más ligero.', {'n': '${(maxBytes / (1024 * 1024)).round()}'}));
    }
    if (file.path.toLowerCase().endsWith('.gif')) return XFile(file.path, name: file.name, mimeType: 'image/gif');
    final path = await _tempImagePath('gif');
    await source.copy(path);
    return XFile(path, name: 'photo.gif', mimeType: 'image/gif');
  }

  final alphaFormat = ascii.startsWith('PNG', 1) || (ascii.startsWith('RIFF') && ascii.endsWith('WEBP'));
  final jpeg = head.length > 2 && head[0] == 0xFF && head[1] == 0xD8;
  if ((alphaFormat || jpeg) && length <= maxBytes && await _pixels(file.path) <= _maxServerPixels) return file;

  try {
    final frame = await PostImageEdit.decodeStill(file.path, maxSide: maxSide);
    final bytes = await _encodeJpeg(frame.rgba, frame.width, frame.height);
    final path = await _tempImagePath('jpg');
    await File(path).writeAsBytes(bytes, flush: true);
    return XFile(path, name: 'photo.jpg', mimeType: 'image/jpeg');
  } catch (_) {
    return file;
  }
}

/// Tope de resolución que acepta el servidor para fotos de perfil y portadas.
const _maxServerPixels = 25000000;

Future<int> _pixels(String path) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final pixels = descriptor.width * descriptor.height;
      descriptor.dispose();
      return pixels;
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return _maxServerPixels + 1;
  }
}

Future<Uint8List> _encodeJpeg(Uint8List rgba, int width, int height) =>
    Isolate.run(() => PostImageEdit.encodeStill(rgba, width, height, 0));

Future<String> _tempImagePath(String ext) async =>
    '${(await getTemporaryDirectory()).path}/profile_${DateTime.now().microsecondsSinceEpoch}.$ext';
