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


  testWidgets('dos publicaciones ocultas consecutivas', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Tx.use(TxPalette.light);
    addTearDown(() => Tx.use(TxPalette.dark));
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final posts = [
      post(1, 'Primera publicación oculta', {'spoiler': true, 'media': [{'type':'image','url':File('assets/emoji/png/1fae2.png').absolute.uri.toString(),'width':300,'height':400}]}),
      post(2, 'Segunda publicación oculta', {'spoiler': true, 'media': [{'type':'image','url':File('assets/emoji/png/2764.png').absolute.uri.toString(),'width':300,'height':400}]}),
      post(3, 'Tercera publicación oculta con texto', {'spoiler': true}),
    ];
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppState(),
      child: MaterialApp(home: Scaffold(body: ListView.builder(
        controller: controller,
        cacheExtent: 1500,
        itemCount: posts.length,
        itemBuilder: (_, i) => PostCard(key: ValueKey(posts[i].id), post: posts[i]),
      ))),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 800));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump();
      }
    }
    void report(String stage) {
      for (final e in find.byType(ParticleReveal, skipOffstage: false).evaluate()) {
        final w = e.widget as ParticleReveal;
        var count = -1;
        void visit(Element c) {
          if (c.widget is CustomPaint) {
            final p = (c.widget as CustomPaint).painter;
            if (p != null && p.runtimeType.toString() == '_ParticlePainter') {
              count = ((p as dynamic).particles as List).length;
            }
          }
          c.visitChildElements(visit);
        }
        visit(e);
        // ignore: avoid_print
        print('$stage ${(w.revision as dynamic)} particles=$count');
      }
    }
    await settle();
    report('initial');
    controller.jumpTo(controller.position.maxScrollExtent);
    await settle();
    report('scrolled');
    expect(find.byType(ParticleReveal), findsWidgets);
    for (final e in find.byType(ParticleReveal).evaluate()) {
      var count = 0;
      void visit(Element c) {
        if (c.widget is CustomPaint) {
          final p = (c.widget as CustomPaint).painter;
          if (p != null && p.runtimeType.toString() == '_ParticlePainter') {
            count = ((p as dynamic).particles as List).length;
          }
        }
        c.visitChildElements(visit);
      }
      visit(e);
      expect(count, greaterThan(0));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('usa el contenido de la publicación si la captura está vacía', (tester) async {
    var revealed = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          for (var i = 0; i < 2; i++)
            SizedBox(
              width: 320,
              height: 180,
              child: ParticleReveal(
                key: ValueKey(i),
                fallbackText: 'Contenido oculto $i',
                onReveal: () => revealed++,
                child: const SizedBox.expand(),
              ),
            ),
        ]),
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump();
    }
    var checked = 0;
    for (final paint in tester.widgetList<CustomPaint>(find.byType(CustomPaint))) {
      final p = paint.painter;
      if (p != null && p.runtimeType.toString() == '_ParticlePainter') {
        checked++;
        expect(((p as dynamic).particles as List).length, greaterThan(0));
      }
    }
    expect(checked, 2);
    expect(revealed, 0);
    await tester.tap(find.byKey(const ValueKey(1)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(revealed, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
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
