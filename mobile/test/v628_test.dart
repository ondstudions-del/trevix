import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/e2ee.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/l10n/en_v628.dart';
import 'package:trevix/l10n/pt_v628.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/birthday/birthday_letter_screen.dart';
import 'package:trevix/screens/messages/chat_style.dart';
import 'package:trevix/screens/messages/chat_style_picker.dart';
import 'package:trevix/screens/messages/group_permissions_screen.dart';
import 'package:trevix/screens/messages/shared_content_screen.dart';
import 'package:trevix/widgets/chat_wallpaper_scenes.dart';
import 'package:trevix/widgets/common.dart';
import 'package:trevix/widgets/glass_clarity_control.dart';
import 'package:trevix/widgets/group_invite_card.dart';

const _themes = ['iris', 'lagoon', 'ember_glow', 'jade', 'cobalt', 'blush', 'mocha', 'slate', 'orchid', 'citrus', 'arctic', 'crimson'];
final _out = Platform.environment['TREVIX_PREVIEW'];

Conversation _group([Map<String, Object?> extra = const {}]) => Conversation.fromJson({
      'id': 7,
      'type': 'group',
      'user': {'id': 0, 'display_name': 'Viajeros'},
      'group': {'title': 'Viajeros', 'role': 'owner', 'is_admin': true, 'members_count': 42, ...extra},
    });

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  if (_out == null) return;
  await tester.runAsync(() async {
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 1.5);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    image.dispose();
  });
}

Future<GlobalKey> _show(WidgetTester tester, Widget child, {Size size = const Size(390, 844)}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Tx.theme(reduceMotion: false, liquidGlass: Appearance.instance.liquidGlass),
      home: child,
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  return key;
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
  for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800]) {
    final file = '$dir/roboto-${w.value >= 700 ? 'bold' : w.value >= 500 ? 'medium' : 'regular'}.ttf';
    out[Tx.display(12, weight: w).fontFamily!] = file;
    out[Tx.body(12, weight: w).fontFamily!] = file;
  }
  return out;
}

Future<void> _loadFonts(Map<String, String> fonts) async {
  for (final f in fonts.entries) {
    final bytes = File(f.value).readAsBytesSync();
    await (FontLoader(f.key)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Tx.use(TxPalette.dark);
    Appearance.instance.liquidGlass = false;
  });

  test('traducciones completas en inglés y portugués', () {
    expect(ptV628.keys.toSet(), enV628.keys.toSet());
    for (final (title, note) in birthdayNotes) {
      expect(enV628.containsKey(title), isTrue);
      expect(enV628.containsKey(note), isTrue);
    }
  });

  test('temas y fondos nuevos', () {
    expect(WallpaperScene.all.length, 16);
    expect(WallpaperScene.all.values.where((s) => s.depth).length, 4);
    for (final t in _themes) {
      expect(ChatPalette.of(t).modern, isTrue, reason: t);
    }
  });

  test('detecta enlaces de grupo', () {
    const code = 'abcdefgh23456789';
    expect(GroupInviteCard.extractCode('Únete https://treviix.app/g.php?c=$code hoy'), code);
    expect(GroupInviteCard.extractCode('treviix.app/g.php?c=$code'), code);
    expect(GroupInviteCard.extractCode('https://evil.com/g.php?c=$code'), isNull);
    expect(GroupInviteCard.extractCode('https://evil.com/treviix.app/g.php?c=$code'), isNull);
  });

  test('permisos de grupo', () {
    final member = _group({'role': 'member', 'is_admin': false, 'permissions': {'photos': false}});
    expect(member.allows('photos'), isFalse);
    expect(member.allows('videos'), isTrue);
    expect(member.allows('add_members'), isFalse);
    expect(Conversation.groupIds.contains(7), isTrue);
    final mod = _group({'role': 'moderator', 'is_admin': false, 'permissions': {'photos': false}});
    expect(mod.allows('photos'), isTrue);
    expect(mod.allows('edit_info'), isFalse);
  });

  test('clasifica contenido cifrado', () {
    final link = Message.fromJson({'id': 1, 'conversation_id': 7, 'e2ee': {'epoch': 1, 'ciphertext': 'x'}})
      ..payload = E2eePayload({'t': 'text', 'b': 'mira https://treviix.app/post.php?id=3.'});
    expect(SharedEntry.of(link).single.url, 'https://treviix.app/post.php?id=3');
    final gif = Message.fromJson({'id': 2, 'conversation_id': 7, 'e2ee': {'epoch': 1, 'ciphertext': 'x'}})
      ..payload = E2eePayload({'t': 'gif', 'g': {'url': 'https://x/y.gif'}});
    expect(SharedEntry.of(gif).single.kind, SharedKind.gif);
  });

  testWidgets('interruptor', (tester) async {
    var on = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (_, set) => Center(child: TxSwitch(value: on, onChanged: (v) => set(() => on = v)))),
      ),
    ));
    await tester.tap(find.byType(TxSwitch));
    await tester.pumpAndSettle();
    expect(on, isTrue);
    await tester.drag(find.byType(TxSwitch), const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(on, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pantallas nuevas', (tester) async {
    final fonts = _fonts();
    await tester.runAsync(() => _loadFonts(fonts));

    final scenes = WallpaperScene.all.entries.toList();
    var key = await _show(
      tester,
      Scaffold(
        body: Wrap(children: [
          for (final s in scenes) SizedBox(width: 180, height: 260, child: ChatWallpaperPreview(scene: s.value)),
        ]),
      ),
      size: const Size(720, 1040),
    );
    await _shot(tester, key, 'fondos');

    for (final dark in [true, false]) {
      Tx.use(dark ? TxPalette.dark : TxPalette.light);
      key = await _show(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => pickChatStyle(context,
                    wallpaper: false, group: true, options: [for (final t in _themes) MapEntry(t, t)], theme: 'iris', background: 'default'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatStylePreview), findsNWidgets(12));
      await _shot(tester, key, 'temas-${dark ? 'dark' : 'light'}');
      await tester.pumpWidget(const SizedBox());
    }
    Tx.use(TxPalette.dark);

    const code = 'abcdefgh23456789';
    GroupInviteCard.seed(code, {'id': 7, 'title': 'Viajeros del mundo', 'description': 'Rutas, fotos y consejos para viajar.', 'visibility': 'public', 'members_count': 128, 'state': 'none'});
    key = await _show(tester, const Scaffold(body: Padding(padding: EdgeInsets.fromLTRB(60, 40, 16, 0), child: Column(children: [GroupInviteCard(code: code)]))));
    expect(find.text('Unirse al grupo'), findsOneWidget);
    await _shot(tester, key, 'grupo');

    final messages = [
      Message.fromJson({'id': 5, 'conversation_id': 7, 'is_mine': true, 'voice': {'url': 'https://x/a.m4a', 'duration': 14}, 'created_at': '2026-12-20T10:00:00'}),
      Message.fromJson({'id': 4, 'conversation_id': 7, 'location': {'lat': 4.6, 'lng': -74.0, 'name': 'Bogotá'}, 'created_at': '2026-12-18T10:00:00'}),
      Message.fromJson({'id': 3, 'conversation_id': 7, 'shared_post': {'id': 9, 'body': 'Mi viaje a la costa'}, 'created_at': '2026-11-10T10:00:00'}),
    ];
    key = await _show(tester, SharedContentScreen(conversation: _group(), preview: messages));
    expect(find.text('Todo · 3'), findsOneWidget);
    await _shot(tester, key, 'contenido');

    key = await _show(tester, GroupPermissionsScreen(conversation: _group(), expanded: true), size: const Size(390, 1000));
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();
    expect(find.text('6 de 7'), findsOneWidget);
    await _shot(tester, key, 'permisos');

    for (var i = 0; i < 6; i++) {
      final data = {'id': 1, 'year': 2026, 'design': i, 'note': i, 'name': 'Valentina'};
      if (i == 0) {
        key = await _show(tester, BirthdayLetterScreen(id: 1, preview: data));
        await _shot(tester, key, 'sobre');
        await tester.tap(find.text('Abrir mi carta'));
        for (var n = 0; n < 12; n++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _shot(tester, key, 'abriendo');
        await tester.pumpWidget(const SizedBox());
      }
      key = await _show(tester, BirthdayLetterScreen(key: ValueKey(i), id: 1, preview: data, startOpen: true));
      expect(find.text('Valentina'), findsOneWidget);
      await _shot(tester, key, 'carta$i');
      await tester.pumpWidget(const SizedBox());
    }

    Appearance.instance.liquidGlass = true;
    for (final dark in [true, false]) {
      Tx.use(dark ? TxPalette.dark : TxPalette.light);
      key = await _show(tester, const Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.all(16), child: GlassClarityControl()))));
      await tester.drag(find.byType(Slider), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(Appearance.instance.glassClarity, lessThan(Appearance.defaultGlassClarity));
      await tester.pumpWidget(const SizedBox());
      key = await _show(tester, const Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.all(16), child: GlassClarityControl()))));
      await _shot(tester, key, 'cristal-${dark ? 'dark' : 'light'}');
      Appearance.instance.glassClarity = Appearance.defaultGlassClarity;
      await tester.pumpWidget(const SizedBox());
    }
    Appearance.instance.liquidGlass = false;
    Tx.use(TxPalette.dark);
    expect(tester.takeException(), isNull);
  });
}

class ChatWallpaperPreview extends StatelessWidget {
  const ChatWallpaperPreview({super.key, required this.scene});

  final WallpaperScene scene;

  @override
  Widget build(BuildContext context) => scene.paint(tilt: scene.depth ? ValueNotifier(const Offset(.6, -.4)) : null);
}
