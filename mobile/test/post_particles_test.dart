import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/widgets/particle_reveal.dart';
import 'package:trevix/widgets/post_card.dart';
import 'package:trevix/widgets/post_music.dart';

Post post(int id, String body, Map<String, dynamic> extra) => Post.fromJson({
      'id': id,
      'body': body,
      'created_at': DateTime.now().toIso8601String(),
      'user': {'id': 2, 'name': 'OND-S', 'username': 'onds'},
      'viewer': {'is_author': true},
      ...extra,
    });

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

  for (final dark in [false, true]) {
    for (final glass in [false, true]) {
      testWidgets('partículas y publicaciones temporales dark=$dark glass=$glass', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 760);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        Tx.use(dark ? TxPalette.dark : TxPalette.light);
        final previous = Appearance.instance.liquidGlass;
        Appearance.instance.liquidGlass = glass;
        addTearDown(() {
          Tx.use(TxPalette.dark);
          Appearance.instance.liquidGlass = previous;
        });

        final key = GlobalKey();
        var revealed = false;
        await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppState(),
      child: MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              backgroundColor: Tx.bg,
              body: StatefulBuilder(
                builder: (context, setState) => ListView(children: [
                  PostCard(post: post(1, 'Este es un secreto que nadie debe leer todavía', {'spoiler': true})),
                  PostCard(
                    post: post(2, 'Se me acabó mi prueba de tres meses', {
                      'temporary': true,
                      'expires_at': DateTime.now().add(const Duration(hours: 24, minutes: 5)).toIso8601String(),
                    }),
                  ),
                  PostCard(
                    post: post(
                      3,
                      'Una publicación normal con un texto un poco más largo. ' * 5,
                      {},
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: revealed
                        ? const Text('Imagen visible')
                        : ParticleReveal(
                            onReveal: () => setState(() => revealed = true),
                            child: Container(
                              height: 90,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                gradient: Tx.brand,
                              ),
                            ),
                          ),
                  ),
                ]),
              ),
            ),
          ),
        )));

        Future<Uint8List> capture(String name) async {
          late Uint8List raw;
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          });
          await tester.pump();
          await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2);
            raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${Directory.systemTemp.path}/trevix-posts-$name-${dark ? 'dark' : 'light'}-${glass ? 'glass' : 'original'}.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
          return raw;
        }

        await tester.pump();
        await capture('initial');
        for (final ms in [400, 700, 1200, 2400]) {
          await tester.pump(Duration(milliseconds: ms));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump();
        }
        final first = await capture('hidden');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 600));
        final second = await capture('moving');
        expect(second, isNot(equals(first)), reason: 'Las partículas se mueven suavemente');

        final bubbles = tester.widgetList<PostNoteBubble>(find.byType(PostNoteBubble));
        expect(bubbles.where((b) => b.temporary), hasLength(1));
        expect(find.text('Quedan 24 h'), findsOneWidget);
        expect(find.byType(TemporaryPostIcon), findsOneWidget);

        await tester.tap(find.byType(ParticleReveal).first);
        await tester.pump();
        // La publicación espera para distinguir el toque simple del doble toque.
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(ParticleReveal), findsOneWidget);
        expect(find.textContaining('Este es un secreto', findRichText: true), findsWidgets);

        await tester.tap(find.byType(ParticleReveal));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Imagen visible'), findsOneWidget);
        await capture('revealed');

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
      });
    }
  }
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
