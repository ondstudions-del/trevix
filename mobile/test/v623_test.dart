import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/live_gif.dart';
import 'package:trevix/core/nav.dart';
import 'package:trevix/core/network.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/widgets/common.dart';
import 'package:trevix/widgets/media.dart';
import 'package:trevix/widgets/post_card.dart';
import 'package:trevix/widgets/post_media_viewer.dart';

Post _post({bool pinned = false}) => Post.fromJson({
      'id': 7,
      'body': 'Hola desde TREVIX',
      'created_at': DateTime.now().toIso8601String(),
      'user': {'id': 2, 'display_name': 'Ana', 'username': 'ana'},
      'viewer': {'is_author': true},
      'counts': {'likes': 3, 'comments': 2, 'shares': 1},
      'pinned': pinned,
      'media': [
        {'type': 'image', 'url': '', 'width': 900, 'height': 1600},
        {'type': 'image', 'url': '', 'width': 1600, 'height': 900},
      ],
    });

Media _img(int w, int h) => Media(type: 'image', url: '', width: w, height: h);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final root = Platform.environment['FLUTTER_ROOT'];
    final candidates = [
      if (root != null) File('$root/bin/cache/artifacts/material_fonts/roboto-regular.ttf'),
      File(r'C:\Windows\Fonts\segoeui.ttf'),
    ];
    final font = candidates.firstWhere((f) => f.existsSync());
    final data = ByteData.sublistView(font.readAsBytesSync());
    gf.assetManifest = _Fonts();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (message) async {
      final name = Uri.decodeFull(utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)));
      if (name.startsWith('test_fonts/')) return data;
      final file = File('build/unit_test_assets/$name');
      if (file.existsSync()) return ByteData.sublistView(file.readAsBytesSync());
      return null;
    });
  });

  void phone(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
  }

  Widget app(Widget child) => ChangeNotifierProvider(create: (_) => AppState(), child: MaterialApp(home: child));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  testWidgets('el visor muestra acciones, menú y oculta los controles', (tester) async {
    phone(tester);
    final post = _post();
    final image = await tester.runAsync(() => createTestImage(width: 90, height: 160));
    imageCache.putIfAbsent(const CachedNetworkImageProvider(''), () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))));
    await tester.pump();
    var shared = 0;
    await tester.pumpWidget(app(PostMediaViewer(
      post: post,
      actions: () => [SheetAction('Opción de prueba', CupertinoIcons.pin, () {})],
      onLike: () async {
        post.liked = true;
        post.likes++;
      },
      onShare: () async => shared++,
    )));
    await settle(tester);
    expect(find.text('Me gusta'), findsOneWidget);
    expect(find.text('Comentar'), findsOneWidget);
    expect(find.text('Compartir'), findsOneWidget);
    expect(find.text('1 de 2'), findsOneWidget);
    expect(find.text('2 comentarios · 1 vez compartida'), findsOneWidget);

    await tester.tap(find.text('Me gusta'));
    await settle(tester);
    expect(post.liked, isTrue);
    expect(find.text('4'), findsOneWidget);

    await tester.tap(find.text('Compartir'));
    await settle(tester);
    expect(shared, 1);

    await tester.tap(find.byTooltip('Más opciones'));
    await settle(tester);
    expect(find.text('Guardar imagen'), findsOneWidget);
    expect(find.text('Opción de prueba'), findsOneWidget);
    Navigator.of(tester.element(find.text('Guardar imagen'))).pop();
    await settle(tester);

    double chrome() => tester.widget<AnimatedOpacity>(find.ancestor(of: find.text('Me gusta'), matching: find.byType(AnimatedOpacity)).last).opacity;
    expect(chrome(), 1);
    await tester.tapAt(const Offset(195, 300));
    await settle(tester);
    expect(chrome(), 0);
    await tester.tapAt(const Offset(195, 300));
    await settle(tester);
    expect(chrome(), 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('el feed respeta cada proporción con un alto compacto', (tester) async {
    phone(tester);
    Future<Size> size(Media m) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              MediaGallery(media: [m], maxHeight: MediaGallery.feedMaxHeight, onVideoTap: () {}),
            ]),
          ),
        ),
      ));
      return tester.getSize(find.byType(MediaGallery));
    }

    final tall = await size(_img(1080, 1920));
    expect(tall.width / tall.height, closeTo(9 / 16, .01));
    expect(tall.height, 400);

    final video = await size(Media(type: 'video', url: '', width: 500, height: 1000));
    expect(video.width / video.height, closeTo(.5, .01));
    expect(video.height, 400);

    final wide = await size(_img(2390, 1000));
    expect(wide.width / wide.height, closeTo(2.39, .01));
    expect(wide.width, 390);

    final ultra = await size(_img(4000, 1000));
    expect(ultra.width / ultra.height, closeTo(3, .01));
    await settle(tester);
  });

  testWidgets('en el carrusel todas las páginas comparten el mismo marco', (tester) async {
    phone(tester);
    int? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: MediaGallery(
            media: [_img(900, 1600), _img(1600, 900)],
            maxHeight: MediaGallery.feedMaxHeight,
            onImageTap: (i) => opened = i,
          ),
        ),
      ),
    ));
    final frame = tester.getSize(find.byType(MediaGallery));
    expect(frame.width, 390);
    expect(frame.height, 400);
    final items = find.descendant(of: find.byType(PageView), matching: find.byType(ClipRRect));
    expect(tester.getRect(items.at(0)).contains(tester.getCenter(find.text('1/2'))), isTrue);
    expect(tester.getSize(items.at(1)), tester.getSize(items.at(0)));
    for (final image in tester.widgetList<NetImage>(find.byType(NetImage))) {
      expect(image.fit, BoxFit.cover);
    }
    await tester.tapAt(tester.getTopLeft(items.at(1)) + const Offset(10, 10));
    expect(opened, 1);
    await settle(tester);
  });

  testWidgets('el ahorro de datos evita la reproducción automática', (tester) async {
    phone(tester);
    final saver = DataSaver.instance;
    addTearDown(() async {
      NetworkStatus.instance.setMobileForTesting(false);
      await saver.setMode(DataSaverMode.auto);
    });
    await saver.setMode(DataSaverMode.auto);
    expect(saver.active, isFalse);
    NetworkStatus.instance.setMobileForTesting(true);
    expect(saver.active, isTrue);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaGallery(
          media: [Media(type: 'video', url: 'https://example.invalid/v.mp4', width: 1080, height: 1920)],
          autoplay: true,
          maxHeight: 400,
          onVideoTap: () {},
        ),
      ),
    ));
    expect(find.byType(FeedAutoVideo), findsNothing);
    expect(find.byType(ReelThumb), findsOneWidget);

    await saver.setMode(DataSaverMode.never);
    expect(saver.active, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('trevix_data_saver'), 'never');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('la publicación anclada muestra su marca en el perfil', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(Scaffold(body: SingleChildScrollView(child: PostCard(post: _post(pinned: true), showPinned: true)))));
    await settle(tester);
    expect(find.text('Anclada'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  test('las fotos live se codifican como GIF en bucle', () {
    final dir = Directory.systemTemp.createTempSync('livegif');
    addTearDown(() => dir.deleteSync(recursive: true));
    final frames = <String>[];
    for (var i = 0; i < 4; i++) {
      final frame = img.Image(width: 640, height: 360);
      img.fill(frame, color: img.ColorRgb8(i * 60, 80, 200));
      final f = File('${dir.path}/$i.jpg')..writeAsBytesSync(img.encodeJpg(frame));
      frames.add(f.path);
    }
    final bytes = LiveGif.encode(frames)!;
    final gif = img.decodeGif(bytes)!;
    expect(gif.numFrames, 4);
    expect(gif.width, 480);
    expect(gif.loopCount, 0);
  });
}

class _Fonts implements AssetManifest {
  @override
  List<String> listAssets() => [
        for (final family in ['Inter', 'SpaceGrotesk'])
          for (final weight in ['Thin', 'ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black'])
            for (final suffix in ['', 'Italic']) 'test_fonts/$family-$weight$suffix.ttf',
        'test_fonts/Inter-Italic.ttf',
        'test_fonts/SpaceGrotesk-Italic.ttf',
      ];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}
