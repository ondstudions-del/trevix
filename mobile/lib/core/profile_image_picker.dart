import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'i18n.dart';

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
