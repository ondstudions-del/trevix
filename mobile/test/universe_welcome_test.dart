import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/l10n/en.dart';
import 'package:trevix/l10n/en_universe.dart';
import 'package:trevix/l10n/pt.dart';
import 'package:trevix/l10n/pt_universe.dart';
import 'package:trevix/screens/intro/universe_glass_demo.dart';
import 'package:trevix/screens/intro/universe_welcome_screen.dart';
import 'package:trevix/widgets/common.dart';

final _out = Platform.environment['TREVIX_PREVIEW'];

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  if (_out == null) return;
  await tester.runAsync(() async {
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    image.dispose();
  });
}

Map<String, String> _fonts() {
  final dir = Platform.environment['TREVIX_FONTS'];
  if (dir == null) return const {};
  final cupertino = Platform.environment['TREVIX_CUPERTINO'];
  final out = <String, String>{
    'Roboto': '$dir/roboto-regular.ttf',
    'MaterialIcons': '$dir/materialicons-regular.otf',
    if (cupertino != null) 'packages/cupertino_icons/CupertinoIcons': cupertino,
  };
  for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700]) {
    final file = '$dir/roboto-${w.value >= 700 ? 'bold' : w.value >= 500 ? 'medium' : 'regular'}.ttf';
    out[Tx.display(12, weight: w).fontFamily!] = file;
    out[Tx.body(12, weight: w).fontFamily!] = file;
  }
  return out;
}

final _themes = <(bool, bool), ThemeData>{};
ThemeData _theme(bool still) => _themes.putIfAbsent((Tx.isDark, still), () => Tx.theme(reduceMotion: still, liquidGlass: !Tx.isDark));

Future<GlobalKey> _show(WidgetTester tester, AppState state, {int page = 0, Size size = const Size(390, 844), bool still = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: ChangeNotifierProvider.value(
      value: state,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(still),
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
        home: UniverseWelcomeScreen(key: UniqueKey(), initialPage: page, music: false),
      ),
    ),
  ));
  if (_out != null) {
    await tester.runAsync(() async {
      final ctx = key.currentContext!;
      for (final a in const ['universe_onds', 'universe_ooodaaa', 'universe_studions', 'universe_odads']) {
        await precacheImage(AssetImage('assets/icon/$a.png'), ctx);
      }
    });
  }
  await tester.pump();
  return key;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Tx.use(TxPalette.dark);
    Appearance.instance.liquidGlass = false;
  });

  test('una instalación existente la ve una sola vez', () async {
    SharedPreferences.setMockInitialValues({'trevix_intro_seen': true});
    final prefs = await SharedPreferences.getInstance();
    expect(await AppState.resolveUniverseWelcome(prefs), isTrue);
    expect(await AppState.resolveUniverseWelcome(prefs), isTrue, reason: 'sigue pendiente hasta terminarla');
    final state = AppState()..universePending = true;
    await state.finishUniverseWelcome();
    expect(state.universePending, isFalse);
    expect(await AppState.resolveUniverseWelcome(prefs), isFalse);
    state.replayUniverseWelcome();
    expect(state.universePending, isTrue);
  });

  test('una instalación nueva no la ve', () async {
    final prefs = await SharedPreferences.getInstance();
    expect(await AppState.resolveUniverseWelcome(prefs), isFalse);
    await AppState().finishIntro();
    expect(prefs.getBool('trevix_intro_seen'), isTrue);
    expect(await AppState.resolveUniverseWelcome(prefs), isFalse);
  });

  test('textos traducidos al inglés y al portugués', () {
    expect(ptUniverse.keys.toSet(), enUniverse.keys.toSet());
    for (final t in [...UniverseWelcomeScreen.copy, 'Novedades de UNIVERSE 6.0', 'Entrar a TREVIX', 'Omitir', 'Siguiente', 'Usar Liquid Glass', 'Puedes cambiarlo cuando quieras en Apariencia.', 'Activar música', 'Silenciar música']) {
      expect(en.containsKey(t), isTrue, reason: 'en: $t');
      expect(pt.containsKey(t), isTrue, reason: 'pt: $t');
    }
  });

  testWidgets('recorre todas las escenas y entra a TREVIX', (tester) async {
    late Map<String, String> fonts;
    runZonedGuarded(() {
      fonts = _fonts();
      _theme(false);
      _theme(true);
      Tx.use(TxPalette.light);
      _theme(true);
      Tx.use(TxPalette.dark);
    }, (_, __) {});
    await tester.runAsync(() async {
      for (final f in fonts.entries) {
        await (FontLoader(f.key)..addFont(Future.value(ByteData.sublistView(File(f.value).readAsBytesSync())))).load();
      }
    });
    final state = AppState()..universePending = true;
    final key = await _show(tester, state);
    await tester.pump(const Duration(milliseconds: 900));
    await _shot(tester, key, 'u00a');
    await tester.pump(const Duration(milliseconds: 900));
    await _shot(tester, key, 'u00');
    await tester.pump(const Duration(milliseconds: 1000));
    for (var i = 1; i < UniverseWelcomeScreen.pageCount; i++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      if (i == 2) await _shot(tester, key, 'morph');
      await tester.pump(const Duration(milliseconds: 500));
      if (i == 13) {
        await tester.pump(const Duration(milliseconds: 1200));
        await _shot(tester, key, 'u13a');
        await tester.pump(const Duration(milliseconds: 1700));
        await _shot(tester, key, 'u13b');
      }
      await tester.pump(const Duration(milliseconds: 3200));
      expect(tester.takeException(), isNull, reason: 'escena $i');
      await _shot(tester, key, 'u${i.toString().padLeft(2, '0')}');
    }
    expect(Appearance.instance.liquidGlass, isTrue);
    await tester.tap(find.text('Entrar a TREVIX'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await _shot(tester, key, 'exit');
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.universePending, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('el interruptor de Liquid Glass guarda la elección', (tester) async {
    final state = AppState()..universePending = true;
    final key = await _show(tester, state, page: UniverseWelcomeScreen.glassPage);
    await tester.pump(const Duration(milliseconds: 2700));
    expect(tester.widget<TxSwitch>(find.byType(TxSwitch)).value, isTrue);
    expect(tester.widget<UniverseGlassDemo>(find.byType(UniverseGlassDemo)).glass, isTrue);
    await tester.tap(find.byType(TxSwitch));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.widget<UniverseGlassDemo>(find.byType(UniverseGlassDemo)).glass, isFalse);
    await _shot(tester, key, 'glass_off');
    await tester.tap(find.byType(TxSwitch));
    await tester.pump(const Duration(milliseconds: 800));
    expect(Appearance.instance.liquidGlass, isFalse, reason: 'se guarda al avanzar');
    await tester.tap(find.text('Siguiente'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(Appearance.instance.liquidGlass, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('omitir antes no cambia Liquid Glass y la repetición respeta lo guardado', (tester) async {
    final state = AppState()..universePending = true;
    await _show(tester, state, still: true);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Omitir'));
    await tester.pump();
    expect(state.universePending, isFalse);
    expect(Appearance.instance.liquidGlass, isFalse);

    state.replayUniverseWelcome();
    await _show(tester, state, page: UniverseWelcomeScreen.glassPage, still: true);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TxSwitch>(find.byType(TxSwitch)).value, isFalse);
    await tester.tap(find.byType(TxSwitch));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Omitir'));
    await tester.pump();
    expect(Appearance.instance.liquidGlass, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('omitir, reducir movimiento y pantalla pequeña', (tester) async {
    Tx.use(TxPalette.light);
    Appearance.instance.liquidGlass = true;
    final state = AppState()..universePending = true;
    for (final page in [0, 1, 12, 13, 14, 15]) {
      final key = await _show(tester, state, page: page, size: const Size(320, 568), still: true);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull, reason: 'escena $page');
      if (page == 14) await _shot(tester, key, 'small');
    }
    await _show(tester, state, size: const Size(320, 568), still: true);
    await tester.tap(find.text('Siguiente'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('UNIVERSE 6.0'), findsOneWidget);
    await tester.tap(find.text('Omitir'));
    await tester.pump();
    expect(state.universePending, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
