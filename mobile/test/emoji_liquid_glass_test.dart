import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/widgets/chat_glass.dart';
import 'package:trevix/core/twemoji.dart';
import 'package:trevix/widgets/common.dart';
import 'package:trevix/widgets/emoji_text.dart';
import 'package:trevix/widgets/liquid_glass.dart';
import 'package:trevix/widgets/liquid_refraction.dart';
import 'package:trevix/widgets/styled_body_controller.dart';
import 'package:trevix/widgets/twemoji_emoji.dart';

void main() {
  setUp(() {
    final previous = Appearance.instance.liquidGlass;
    Appearance.instance.liquidGlass = true;
    addTearDown(() => Appearance.instance.liquidGlass = previous);
  });

  testWidgets('el vidrio líquido respeta el ajuste y restaura el diseño original', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final a = Appearance.instance;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = platform;
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        try {
          await a.load();
        } catch (_) {}
      });
      expect(a.liquidGlass, platform == TargetPlatform.iOS);
    }
    debugDefaultTargetPlatformOverride = null;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<int>(
          valueListenable: _glassTick,
          builder: (_, __, ___) => Column(children: [
            IconBadgeButton(icon: Icons.search, liquidGlass: true, onTap: () {}),
            GlassBar(liquid: true, liquidTitle: true, showBack: false, titleWidget: const Text('Chats')),
            Expanded(
              child: ChatGlassBackground(
                child: ChatGlass(
                  original: (child) => Container(key: const ValueKey('original'), color: Tx.surface1, child: child),
                  child: const Text('Mensaje'),
                ),
              ),
            ),
          ]),
        ),
      ),
    ));

    await a.setLiquidGlass(true);
    _glassTick.value++;
    await tester.pump();
    expect(find.byType(LiquidGlassPane), findsNWidgets(3));
    expect(find.byKey(const ValueKey('original')), findsNothing);

    await a.setLiquidGlass(false);
    _glassTick.value++;
    await tester.pump();
    expect(find.byType(LiquidGlassPane), findsNothing);
    expect(find.byKey(const ValueKey('original')), findsOneWidget);
    expect(find.text('Mensaje'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('trevix_liquid_glass'), isFalse);
    expect(tester.takeException(), isNull);
  });
  testWidgets('los campos muestran emojis y conservan el cursor',
      (tester) async {
    await tester.runAsync(() => TwemojiCatalog.ensureLoaded());
    const emojis = ['😀', '❤️', '👍🏽', '🇲🇽', '👨‍👩‍👧'];
    final value = 'Hola ${emojis.join(' ')} fin';
    final c = EmojiEditingController(text: value);
    final styled = StyledBodyController(markdown: '**Hola 😀** y 😂');
    final plain = TextEditingController(text: 'Ana 😀');

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          TextField(controller: c),
          TextField(controller: styled),
          EmojiNameField(
              controller: plain, decoration: const InputDecoration()),
        ]),
      ),
    ));
    await tester.pump();

    final context = tester.element(find.byType(TextField).first);
    final span = c.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false);
    expect(
        span.toPlainText(includeSemanticsLabels: false).length, value.length);
    final s = styled.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false);
    expect(s.toPlainText(includeSemanticsLabels: false).length,
        styled.text.length);
    expect(find.byType(TwemojiEmoji), findsNWidgets(8));

    final editable = tester
        .state<EditableTextState>(find.byType(EditableText).first)
        .renderEditable;
    final end =
        editable.getLocalRectForCaret(TextPosition(offset: value.length));
    final start = editable.getLocalRectForCaret(const TextPosition(offset: 0));
    expect(end.left, greaterThan(start.left));

    await tester.enterText(find.byType(TextField).first, 'Nuevo 😂');
    expect(c.text, 'Nuevo 😂');
    expect(c.selection.baseOffset, c.text.length);
    for (final emoji in emojis) {
      await tester.enterText(find.byType(TextField).first, 'A${emoji}B');
      c.selection = TextSelection.collapsed(offset: 1 + emoji.length);
      await tester.pump();
      final after =
          editable.getLocalRectForCaret(TextPosition(offset: 1 + emoji.length));
      final before =
          editable.getLocalRectForCaret(const TextPosition(offset: 1));
      expect(after.left, greaterThan(before.left), reason: emoji);

      await tester.enterText(find.byType(TextField).first, 'AB');
      expect(c.text, 'AB');
      expect(c.selection.baseOffset, 2);
    }

    await tester.enterText(find.byType(TextField).last, 'Luis 😀');
    expect(plain.text, 'Luis 😀');
    plain.text = 'Eva ❤️';
    await tester.pump();
    final mirrored =
        tester.widget<EditableText>(find.byType(EditableText).last).controller;
    expect(mirrored.text, 'Eva ❤️');
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    styled.dispose();
    plain.dispose();
  });

  for (final dark in [true, false]) {
    testWidgets('vidrio líquido en modo ${dark ? 'oscuro' : 'claro'}',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Tx.use(dark ? TxPalette.dark : TxPalette.light);
      addTearDown(() => Tx.use(TxPalette.dark));
      await tester.runAsync(() async {
        final program =
            await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
        program.fragmentShader().dispose();
      });

      final key = GlobalKey();
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: Scaffold(
            body: Stack(children: [
              Positioned.fill(
                child: CustomPaint(painter: _Stripes(dark: dark)),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: GlassBar(
                  showBack: false,
                  transparent: true,
                  titleWidget: const Text('TREVIX'),
                  actions: [
                    IconBadgeButton(
                        icon: Icons.movie,
                        liquidGlass: true,
                        onTap: () => taps++),
                    IconBadgeButton(
                        icon: Icons.search,
                        liquidGlass: true,
                        onTap: () => taps++),
                    IconBadgeButton(
                        icon: Icons.send,
                        liquidGlass: true,
                        onTap: () => taps++),
                  ],
                ),
              ),
              const Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                height: 64,
                child: LiquidGlassPane(
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                  refraction: true,
                  child: Center(child: Text('Inicio')),
                ),
              ),
            ]),
          ),
        ),
      ));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(LiquidGlassPane), findsNWidgets(4));
      expect(
        find.descendant(
            of: find.byType(GlassBar), matching: find.byType(LiquidGlassPane)),
        findsNWidgets(3),
      );
      final supported = ui.ImageFilter.isShaderFilterSupported;
      expect(
        find.descendant(
            of: find.byType(LiquidRefraction),
            matching: find.byType(BackdropFilter)),
        supported ? findsNothing : findsNWidgets(4),
      );
      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final raw =
            (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${Directory.systemTemp.path}/trevix-glass-${dark ? 'dark' : 'light'}.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
        int channel(int x, int y, int c) =>
            raw.getUint8((y * image.width + x) * 4 + c);
        // El menú superior deja pasar el fondo sin alterarlo.
        for (final x in [200, 208, 220]) {
          for (var c = 0; c < 3; c++) {
            expect(channel(x, 26, c), channel(x, 200, c));
          }
        }
        // El centro del cristal sigue mostrando el contenido de detrás.
        var difference = 0;
        for (var c = 0; c < 3; c++) {
          difference += (channel(224, 548, c) - channel(236, 548, c)).abs();
        }
        expect(difference, greaterThan(60));
        image.dispose();
      });
    });
  }

  testWidgets(
      'la refracción curva el fondo y las superficies anidadas usan el cristal simple',
      (tester) async {
    final key = GlobalKey();
    final offset = ValueNotifier<double>(40);
    addTearDown(offset.dispose);
    await tester.runAsync(() async {
      await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    });
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: Stack(children: [
          Positioned.fill(
              child: CustomPaint(painter: const _Stripes(dark: true))),
          ValueListenableBuilder<double>(
            valueListenable: offset,
            builder: (_, top, child) => Positioned(
                left: 100, top: top, width: 300, height: 160, child: child!),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: LiquidRefraction(
                radius: BorderRadius.all(Radius.circular(28)),
                fallback: ui.ImageFilter.blur(sigmaX: 0.01, sigmaY: 0.01),
                child: LiquidGlassScope(
                  child: Center(
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: LiquidRefraction(
                        radius: BorderRadius.all(Radius.circular(20)),
                        fallback:
                            ui.ImageFilter.blur(sigmaX: 0.01, sigmaY: 0.01),
                        child: SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    ));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    final supported = ui.ImageFilter.isShaderFilterSupported;
    expect(find.byType(BackdropFilter),
        supported ? findsOneWidget : findsNWidgets(2));

    if (supported) {
      Future<void> check(int top) async {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final ratio = tester.view.devicePixelRatio.round();
          final image = await boundary.toImage(pixelRatio: ratio.toDouble());
          final raw =
              (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          int diff(int y) {
            var total = 0;
            for (var x = 110; x < 390; x++) {
              for (var c = 0; c < 3; c++) {
                final a = ((y * ratio) * image.width + x * ratio) * 4 + c;
                final b = ((500 * ratio) * image.width + x * ratio) * 4 + c;
                total += (raw.getUint8(a) - raw.getUint8(b)).abs();
              }
            }
            return total;
          }

          // Las franjas verticales se desplazan sobre todo en los bordes laterales.
          expect(diff(top + 80), greaterThan(1000), reason: 'posición $top');
          expect(diff(top - 10), 0, reason: 'posición $top');
          expect(diff(top + 170), 0, reason: 'posición $top');
          image.dispose();
        });
      }

      await check(40);
      offset.value = 240;
      await tester.pump();
      await check(240);
    }
    expect(tester.takeException(), isNull);
  });
}

final _glassTick = ValueNotifier<int>(0);

class _Stripes extends CustomPainter {
  const _Stripes({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size,
        Paint()..color = dark ? TxPalette.dark.bg : TxPalette.light.bg);
    for (var x = 0.0; x < size.width; x += 24) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 12, size.height),
        Paint()..color = (x ~/ 24).isEven ? Tx.purple : Tx.cyan,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Stripes oldDelegate) =>
      oldDelegate.dark != dark;
}
