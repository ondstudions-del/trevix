import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/drafts.dart';
import 'package:trevix/core/i18n.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/editor/media_editor_screen.dart';
import 'package:trevix/screens/editor/media_library_screen.dart';
import 'package:trevix/screens/post/composer_screen.dart';
import 'package:trevix/screens/stories/story_collage.dart';
import 'package:trevix/widgets/common.dart';
import 'package:trevix/widgets/liquid_glass.dart';
import 'package:trevix/widgets/media_gallery.dart';
import 'package:trevix/widgets/particle_reveal.dart';
import 'package:trevix/widgets/upload_progress.dart';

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


  late Directory dir;
  late String photo1;
  late String photo2;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('trevix-editor-test');
    Future<String> make(String name, Color color) async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawRect(const Rect.fromLTWH(0, 0, 120, 80), Paint()..color = color);
      final image = await rec.endRecording().toImage(120, 80);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final f = File('${dir.path}/$name.png');
      await f.writeAsBytes(data!.buffer.asUint8List());
      return f.path;
    }
    photo1 = await make('one', const Color(0xFFE11D48));
    photo2 = await make('two', const Color(0xFF2563EB));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
  });

  tearDownAll(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> settle(WidgetTester tester, [int rounds = 6]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 40 && !condition(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Widget app(Widget home) {
    final state = AppState();
    state.me = Me.fromJson({'id': 1, 'name': 'Ana', 'username': 'ana', 'email': 'ana@example.com'});
    return ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(home: home),
    );
  }

  void configure(WidgetTester tester, bool dark, bool glass) {
    Lang.instance.code = 'es';
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Tx.use(dark ? TxPalette.dark : TxPalette.light);
    final previous = Appearance.instance.liquidGlass;
    Appearance.instance.liquidGlass = glass;
    addTearDown(() {
      Tx.use(TxPalette.dark);
      Appearance.instance.liquidGlass = previous;
      Appearance.instance.reduceMotion = false;
      postUpload.dismiss();
      storyUpload.dismiss();
    });
  }

  for (final dark in [false, true]) {
    for (final glass in [false, true]) {
      final name = 'dark=$dark glass=$glass';

      testWidgets('crear publicación y biblioteca $name', (tester) async {
        configure(tester, dark, glass);
        await tester.pumpWidget(app(const ComposerScreen()));
        await settle(tester, 3);

        expect(find.text(tr('Galería')), findsOneWidget);
        expect(find.byTooltip(tr('Fotos')), findsNothing);
        expect(find.byTooltip(tr('Cámara')), findsNothing);
        expect(find.byTooltip(tr('Video')), findsNothing);
        expect(find.text(tr('Fondo')), findsOneWidget);

        await tester.tap(find.text(tr('Fondo')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('Fondo')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(find.byTooltip(tr('Más opciones')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(tr('Opciones de la publicación')), findsOneWidget);
        await tester.ensureVisible(find.byType(TxSwitch).first);
        await tester.tap(find.byType(TxSwitch).first);
        await tester.pump();
        Navigator.of(tester.element(find.text(tr('Opciones de la publicación')))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(tr('Contenido oculto')), findsOneWidget);

        await tester.tap(find.text(tr('Galería')));
        await settle(tester, 6);
        expect(find.byType(MediaLibraryScreen), findsOneWidget);
        var gallery = tester.widget<PhoneGallery>(find.byType(PhoneGallery));
        expect(gallery.exclusiveVideos, isTrue);
        expect(gallery.photosOnly, isFalse);
        expect(find.text(tr('Cámara')), findsOneWidget);
        expect(find.text(tr('Collage')), findsOneWidget);

        Navigator.of(tester.element(find.byType(MediaLibraryScreen))).pop();
        await settle(tester, 4);
        await tester.tap(find.text(tr('Hilo')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('Galería')));
        await settle(tester, 6);
        gallery = tester.widget<PhoneGallery>(find.byType(PhoneGallery));
        expect(gallery.photosOnly, isTrue);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('editar y exportar fotos $name', (tester) async {
        configure(tester, dark, glass);
        List<EditedMedia>? result;
        var returned = false;
        await tester.pumpWidget(app(Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  returned = false;
                  result = await editMedia(context, [
                    MediaEditItem(path: photo1),
                    MediaEditItem(path: photo2),
                  ], allowMotion: false);
                  returned = true;
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        )));

        await tester.tap(find.text('Abrir'));
        await settle(tester, 10);
        expect(find.byType(MediaEditorScreen), findsOneWidget);
        expect(find.byType(LiquidGlassPane), glass ? findsWidgets : findsNothing);

        await tester.tap(find.text(tr('Encuadre')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('1:1')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byTooltip(tr('Deshacer')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('4:5')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(find.text(tr('Filtros')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('Blanco y negro')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byTooltip(tr('Restablecer')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(find.text(tr('Encuadre')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(tr('1:1')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tap(find.text(tr('Texto')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.enterText(find.byType(TextField), 'Hola');
        await tester.tap(find.widgetWithText(TextButton, tr('Listo')));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Hola'), findsOneWidget);

        await tester.tap(find.text(tr('Listo')));
        await waitFor(tester, () => returned);
        expect(returned, isTrue);
        expect(result, isNotNull);
        expect(result!.length, 2);
        expect(result![0].path, isNot(photo1));
        expect(result![1].path, photo2);
        final size = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(await File(result![0].path).readAsBytes());
          final frame = await codec.getNextFrame();
          final s = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
          frame.image.dispose();
          codec.dispose();
          return s;
        });
        expect(size!.width, closeTo(size.height, 2));

        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Abrir'));
        await settle(tester, 8);
        expect(find.text(tr('Usar original')), findsNothing);
        await tester.tap(find.byTooltip(tr('Más opciones')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.text(tr('Usar original')));
        await tester.pump(const Duration(milliseconds: 400));
        await waitFor(tester, () => returned);
        expect(result!.map((e) => e.path).toList(), [photo1, photo2]);

        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Abrir'));
        await settle(tester, 8);
        await tester.tap(find.byTooltip(tr('Cancelar')));
        await waitFor(tester, () => returned);
        expect(result, isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('collage y opciones del chat $name', (tester) async {
        configure(tester, dark, glass);
        String? collage;
        await tester.pumpWidget(app(Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                collage = await Navigator.of(context).push<String>(MaterialPageRoute(
                  builder: (_) => StoryCollageScreen(initialPhotos: [photo1, photo2]),
                ));
              },
              child: const Text('Abrir'),
            ),
          ),
        )));
        await tester.tap(find.text('Abrir'));
        await settle(tester, 8);
        expect(find.byType(LiquidGlassPane), glass ? findsWidgets : findsNothing);
        await tester.tap(find.text(tr('1:1')));
        await tester.pump();
        await tester.tap(find.text(tr('Siguiente')));
        await waitFor(tester, () => collage != null);
        expect(collage, isNotNull);
        final dims = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(await File(collage!).readAsBytes());
          final frame = await codec.getNextFrame();
          final s = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
          frame.image.dispose();
          codec.dispose();
          return s;
        });
        expect(dims!.width, closeTo(dims.height, 2));

        final chat = ChatMediaOptions();
        await tester.pumpWidget(app(MediaEditorScreen(
          items: [MediaEditItem(path: photo1)],
          chat: chat,
          confirmLabel: 'Enviar',
        )));
        await settle(tester, 8);
        expect(find.text(tr('Añade un comentario…')), findsOneWidget);
        expect(find.byTooltip('Enviar'), findsOneWidget);
        await tester.tap(find.text(tr('Filtros')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byTooltip(tr('Cerrar')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(tr('Blanco y negro')), findsNothing);
        await tester.tap(find.byTooltip(tr('Vista temporal')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.text(tr('1 vez')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(chat.view, 0);
        expect(find.text(tr('Se podrá ver una sola vez.')), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('barra de carga $name', (tester) async {
        configure(tester, dark, glass);
        var opened = false;
        await tester.pumpWidget(app(const Scaffold(body: UploadProgressList(userId: 1))));

        final id = postUpload.start(kind: UploadKind.reel, userId: 1);
        await tester.pump();
        expect(find.text(tr('Reel')), findsOneWidget);
        expect(find.text(tr('Preparando…')), findsOneWidget);
        expect(find.byType(LiquidGlassPane), glass ? findsOneWidget : findsNothing);

        postUpload.transfer(id, .5);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(tr('Subiendo…')), findsOneWidget);

        postUpload.transfer(id, 1);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(tr('Finalizando…')), findsOneWidget);
        expect(find.text('100 %'), findsNothing);

        postUpload.success(id);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(tr('Publicado')), findsOneWidget);
        expect(find.byIcon(CupertinoIcons.checkmark_circle_fill), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(UploadProgressBar), findsNothing);

        final story = storyUpload.start(kind: UploadKind.story, userId: 1);
        await tester.pump();
        expect(find.text(tr('Historia')), findsOneWidget);
        storyUpload.fail(story, 'Sin conexión', openDraft: (_) async => opened = true);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Sin conexión'), findsOneWidget);
        await tester.tap(find.text(tr('Abrir borrador')));
        await tester.pump();
        expect(opened, isTrue);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('borrador muestra sus fotos sin abrir el editor', (tester) async {
    configure(tester, true, false);
    final draft = Draft(
      id: 'd1',
      kind: 'post',
      userId: 1,
      savedAt: DateTime.now(),
      data: {'format': 'post', 'body': 'Borrador'},
      files: {'image0': photo1, 'image1': photo2},
    );
    await tester.pumpWidget(app(ComposerScreen(draft: draft)));
    await settle(tester, 4);
    expect(find.byType(MediaEditorScreen), findsNothing);
    expect(find.text(tr('Editar')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('partículas se detienen con movimiento reducido y fuera de pantalla', (tester) async {
    configure(tester, true, false);
    final key = GlobalKey();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);

    Widget build(bool reduced) => app(MediaQuery(
          data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduced),
          child: RepaintBoundary(
            key: key,
            child: Scaffold(
              body: SingleChildScrollView(
                controller: scroll,
                child: Column(children: [
                  ParticleReveal(
                    onReveal: () {},
                    child: Container(width: 300, height: 120, color: Colors.purple),
                  ),
                  const SizedBox(height: 2000),
                ]),
              ),
            ),
          ),
        ));

    Animation<double> drift() {
      final paints = tester.widgetList<CustomPaint>(find.descendant(
        of: find.byType(ParticleReveal),
        matching: find.byType(CustomPaint),
      ));
      for (final p in paints) {
        final painter = p.painter;
        if (painter != null && painter.runtimeType.toString() == '_ParticlePainter') {
          return (painter as dynamic).drift as Animation<double>;
        }
      }
      throw StateError('No se encontraron partículas');
    }

    await tester.pumpWidget(build(false));
    await settle(tester, 6);
    var a = drift().value;
    await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
    expect(drift().value, isNot(a));

    scroll.jumpTo(1200);
    await tester.pump(const Duration(milliseconds: 450));
    a = drift().value;
    await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
    expect(drift().value, a);

    scroll.jumpTo(0);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpWidget(build(true));
    await tester.pump(const Duration(milliseconds: 450));
    a = drift().value;
    await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
    expect(drift().value, a);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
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
