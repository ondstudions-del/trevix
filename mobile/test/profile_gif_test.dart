import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:trevix/core/api.dart';
import 'package:trevix/core/profile_image_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('trevix-profile-gif');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
  });

  tearDown(() => dir.delete(recursive: true));

  Future<XFile> file(String name, List<int> bytes) async {
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(bytes);
    return XFile(f.path);
  }

  Uint8List gif() {
    final a = img.Image(width: 16, height: 16)..addFrame(img.Image(width: 16, height: 16)..clear(img.ColorRgb8(255, 0, 0)));
    return img.encodeGif(a);
  }

  test('un GIF conserva su animación aunque venga sin extensión', () async {
    final bytes = gif();
    final out = await prepareGalleryImage(await file('picked', bytes), maxSide: 8, maxBytes: 1 << 20);
    expect(out.path, endsWith('.gif'));
    expect(isGifFile(out), isTrue);
    final upload = await profileImageUpload('cover', out);
    expect(upload.bytes, bytes);
    expect(upload.filename, endsWith('.gif'));
  });

  test('avisa si el GIF supera el límite', () async {
    final picked = await file('big.gif', gif());
    await expectLater(prepareGalleryImage(picked, maxSide: 100, maxBytes: 10), throwsA(isA<ApiException>()));
  });

  test('reduce las fotos fijas que superan el límite', () async {
    final png = img.encodePng(img.Image(width: 400, height: 200));
    final picked = await file('photo.png', png);
    final out = await prepareGalleryImage(picked, maxSide: 100, maxBytes: png.length - 1);
    expect(out.path, endsWith('.jpg'));
    final decoded = img.decodeJpg(File(out.path).readAsBytesSync())!;
    expect((decoded.width, decoded.height), (100, 50));
  });
}
