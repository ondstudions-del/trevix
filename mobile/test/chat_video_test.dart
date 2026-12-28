import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/api.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/i18n.dart';
import 'package:trevix/core/nav.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/l10n/en.dart';
import 'package:trevix/l10n/pt.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/editor/media_editor_screen.dart';
import 'package:trevix/screens/messages/chat_bubble.dart';
import 'package:trevix/screens/messages/chat_screen.dart';
import 'package:trevix/screens/messages/chat_style.dart';
import 'package:trevix/screens/messages/chat_video.dart';
import 'package:trevix/screens/messages/chat_video_viewer.dart';
import 'package:trevix/widgets/common.dart';
import 'package:trevix/widgets/liquid_glass.dart';
import 'package:video_player/video_player.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

Map<String, dynamic> _video(int id, {String body = '', bool mine = true, int w = 1280, int h = 720, String? url, String? edited}) => {
      'id': id,
      'conversation_id': 5,
      'sender_id': mine ? 1 : 2,
      'is_mine': mine,
      'body': body,
      'created_at': DateTime(2026, 12, 20, 10, id).toIso8601String(),
      'video': {'url': url ?? 'https://example.com/$id.mp4', 'duration': 60, 'width': w, 'height': h},
      if (edited != null) 'edited_at': edited,
    };

Message _m(int id, {String body = '', bool mine = true, int w = 1280, int h = 720}) =>
    Message.fromJson(_video(id, body: body, mine: mine, w: w, h: h));

http.Response _ok(Object? data, [Map<String, dynamic>? meta]) => http.Response(
      jsonEncode({'ok': true, 'data': data, 'meta': meta ?? {}}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  late Directory dir;
  late _FakeVideo video;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('trevix-chat-video');
    final root = Platform.environment['FLUTTER_ROOT'];
    final font = [
      if (root != null) File('$root/bin/cache/artifacts/material_fonts/roboto-regular.ttf'),
      File(r'C:\Windows\Fonts\segoeui.ttf'),
    ].firstWhere((f) => f.existsSync());
    final data = ByteData.sublistView(font.readAsBytesSync());
    gf.assetManifest = _Fonts();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final name = Uri.decodeFull(utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)));
      if (name.startsWith('test_fonts/')) return data;
      final file = File('build/unit_test_assets/$name');
      if (file.existsSync()) return ByteData.sublistView(file.readAsBytesSync());
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    messenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
  });

  tearDownAll(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  setUp(() {
    Lang.instance.code = 'es';
    video = _FakeVideo();
    VideoPlayerPlatform.instance = video;
    ChatVideoAutoplay.positions.clear();
    final previous = api.replaceClientForTesting(MockClient((_) async => _ok(const [])));
    addTearDown(() => api.replaceClientForTesting(previous));
  });

  void configure(WidgetTester tester, {bool dark = true, bool glass = true}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    Tx.use(dark ? TxPalette.dark : TxPalette.light);
    final previous = Appearance.instance.liquidGlass;
    Appearance.instance.liquidGlass = glass;
    addTearDown(() {
      Tx.use(TxPalette.dark);
      Appearance.instance.liquidGlass = previous;
      Appearance.instance.reduceMotion = false;
    });
  }

  Widget app(Widget home) {
    final state = AppState();
    state.me = Me.fromJson({'id': 1, 'name': 'Ana', 'username': 'ana', 'email': 'ana@example.com'});
    Lang.instance.choice = 'es';
    Lang.instance.code = 'es';
    return ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Tx.theme(liquidGlass: Appearance.instance.liquidGlass),
        home: home,
      ),
    );
  }

  Future<void> settle(WidgetTester tester, [int rounds = 6]) async {
    for (var i = 0; i < rounds; i++) {
      for (var io = 0; io < 3; io++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
        await tester.pump(const Duration(milliseconds: 30));
      }
    }
  }

  Future<void> clear(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    await tester.pump(const Duration(seconds: 5));
  }

  Widget bubble(Message m, {ChatVideoOpener? onVideo}) => ChatBubble(
        message: m,
        palette: ChatPalette.of('trevix'),
        first: true,
        last: true,
        showTime: true,
        onLongPress: () {},
        onVideo: onVideo,
      );

  test('el tamaño del video sigue su proporción', () {
    final wide = chatVideoSize(16 / 9, 400);
    expect(wide.width, 300);
    expect(wide.width / wide.height, closeTo(16 / 9, .01));
    final tall = chatVideoSize(9 / 16, 280);
    expect(tall.height, greaterThan(tall.width));
    expect(tall.height, lessThanOrEqualTo(380 * 1.15 + .1));
    expect(chatVideoSize(double.nan, 200).width, lessThanOrEqualTo(200));
  });

  test('los saltos de 10 segundos respetan los límites', () {
    const total = Duration(seconds: 30);
    expect(chatVideoSeek(const Duration(seconds: 5), total, 10), const Duration(seconds: 15));
    expect(chatVideoSeek(const Duration(seconds: 5), total, -10), Duration.zero);
    expect(chatVideoSeek(const Duration(seconds: 25), total, 10), total);
    expect(chatVideoSpeedLabel(1.5), '1.5x');
    expect(chatVideoSpeedLabel(2), '2x');
  });

  test('la galería recorre los videos y suma los antiguos', () {
    final text = Message.fromJson({'id': 4, 'conversation_id': 5, 'body': 'hola'});
    final current = _m(3);
    final g = ChatVideoGallery([_m(2), current, text, _m(6)], current, olderThan: 2);
    expect(g.items.map((m) => m.id), [6, 3, 2]);
    expect(g.number, 2);
    expect(g.moveTo(3), isFalse);
    expect(g.moveTo(2), isTrue);
    expect(g.current.id, 2);
    expect(g.addOlder([_m(1), _m(2)]), 1);
    expect(g.current.id, 2);
    expect(g.number, 2);
  });

  test('un video editado sustituye al anterior', () {
    final m = _m(7, body: 'antes')..localPath = 'viejo.mp4';
    expect(canEditChatVideo(m), isTrue);
    expect(canEditChatVideo(_m(8, mine: false)), isFalse);
    expect(canEditChatVideo(Message.fromJson({..._video(9), 'forwarded': true})), isFalse);
    final next = Message.fromJson(_video(7, body: 'después', url: 'https://example.com/nuevo.mp4', edited: '2026-12-20T11:00:00'));
    expect(m.sameContent(next), isFalse);
    m.updateFrom(next);
    expect(m.video!.url, 'https://example.com/nuevo.mp4');
    expect(m.text, 'después');
    expect(m.localPath, isNull);
    expect(m.mediaKey, next.mediaKey);
    expect(m.mediaKey, isNot('7'));
    expect(m.sameContent(next), isTrue);
  });

  test('los textos nuevos del visor están traducidos', () {
    for (final k in ['Descargar video', 'Guardar video', 'Ver en el chat', 'Editar video', 'Velocidad', 'Pantalla completa']) {
      expect(en[k], isNotNull, reason: k);
      expect(pt[k], isNotNull, reason: k);
    }
  });

  testWidgets('el video llena la burbuja y se reproduce sin sonido', (tester) async {
    configure(tester);
    final m = _m(1, body: 'Un comentario largo que ocupa varias líneas debajo del video sin dejar huecos a un lado');
    (Message, Duration, Rect?)? opened;
    await tester.pumpWidget(app(Scaffold(
      body: ListView(reverse: true, children: [bubble(m, onVideo: (a, b, c) => opened = (a, b, c))]),
    )));
    await settle(tester);
    final tile = tester.getRect(find.byType(ChatVideoTile));
    final box = tester.getRect(find.ancestor(of: find.byType(ChatVideoTile), matching: find.byType(LiquidGlassPane)).first);
    expect(box.width, closeTo(tile.width, .5));
    expect(box.bottom, greaterThan(tile.bottom));
    expect(video.players.length, 1);
    expect(video.volumes.values.single, 0);
    expect(video.looping.values.single, isTrue);

    await tester.tap(find.byType(ChatVideoTile));
    await tester.pump();
    expect(opened?.$1.id, 1);
    expect(opened?.$3, tile);
    await clear(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('como mucho dos videos se reproducen a la vez', (tester) async {
    configure(tester);
    await tester.pumpWidget(app(Scaffold(
      body: ListView(children: [
        for (var i = 1; i <= 3; i++) Align(child: ChatVideoTile(message: _m(i), size: const Size(200, 120), radius: BorderRadius.zero)),
      ]),
    )));
    await settle(tester);
    expect(find.byType(VideoPlayer), findsNWidgets(2));
    await clear(tester);
    expect(video.playing, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el visor tiene sonido, saltos, navegación y menú', (tester) async {
    configure(tester, dark: false);
    final current = _m(2, body: 'Mira esto');
    final gallery = ChatVideoGallery([_m(1), current, _m(3, mine: false)], current);
    Message? replied;
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => openChatVideos(
            context,
            gallery: gallery,
            position: const Duration(seconds: 12),
            origin: const Rect.fromLTWH(20, 200, 240, 135),
            host: ChatVideoHost(nameOf: (_) => 'Ana', allowSave: true, onReply: (m) => replied = m, onEdit: (_, __) async => null),
          ),
          child: const Text('Abrir'),
        ),
      ),
    )));
    await tester.tap(find.text('Abrir'));
    await settle(tester);
    expect(find.textContaining('2 de 3'), findsOneWidget);
    final id = video.players.keys.single;
    expect(video.volumes[id], 1);
    expect(video.positions[id], const Duration(seconds: 12));

    await tester.tap(find.byTooltip(tr('Adelantar 10 segundos')));
    await settle(tester, 1);
    expect(video.positions[id], const Duration(seconds: 22));
    await tester.tap(find.byTooltip(tr('Retroceder 10 segundos')));
    await settle(tester, 1);
    expect(video.positions[id], const Duration(seconds: 12));

    await tester.tapAt(const Offset(340, 300));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(const Offset(340, 300));
    await settle(tester, 1);
    expect(video.positions[id], const Duration(seconds: 22));

    await tester.tap(find.byTooltip(tr('Silenciar')));
    await settle(tester, 1);
    expect(video.volumes[id], 0);

    await tester.tap(find.byTooltip(tr('Velocidad')));
    await settle(tester);
    await tester.tap(find.text('2x'));
    await settle(tester);
    expect(video.speeds[id], 2);

    await tester.tap(find.byTooltip(tr('Pantalla completa')));
    await settle(tester, 3);
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 1);
    await tester.binding.handlePopRoute();
    await settle(tester, 3);
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 0);

    await tester.tap(find.byTooltip(tr('Más opciones')));
    await settle(tester);
    for (final label in ['Guardar video', 'Ver en el chat', 'Responder', 'Compartir', 'Editar video']) {
      expect(find.text(tr(label)), findsOneWidget, reason: label);
    }
    Navigator.of(tester.element(find.text(tr('Guardar video')))).pop();
    await settle(tester);

    await tester.flingFrom(const Offset(100, 250), const Offset(250, 0), 1200);
    await settle(tester, 8);
    expect(gallery.current.id, 1);
    expect(find.textContaining('1 de 3'), findsOneWidget);

    await tester.dragFrom(const Offset(195, 250), const Offset(0, 260));
    await settle(tester, 6);
    expect(find.byType(ChatVideoViewer), findsNothing);
    expect(replied, isNull);
    await clear(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el vidrio de una pantalla negra es oscuro en modo claro', (tester) async {
    configure(tester, dark: false);
    late BuildContext inside;
    await tester.pumpWidget(app(Builder(
      builder: (context) => TxDark.scope(
        context,
        Scaffold(
          backgroundColor: Colors.black,
          body: Builder(builder: (context) {
            inside = context;
            return Column(children: [
              const LiquidGlass(child: SizedBox(width: 80, height: 40)),
              SoftButton(label: 'Secondary', onPressed: () {}),
            ]);
          }),
        ),
      ),
    )));
    await settle(tester, 2);
    expect(TxDark.isScoped(inside), isTrue);
    final label = tester.widget<Text>(find.text('Secondary'));
    expect(label.style!.color, TxDark.text);
    final paint = tester.widgetList<CustomPaint>(find.descendant(of: find.byType(LiquidGlass).first, matching: find.byType(CustomPaint))).first;
    expect((paint.painter as dynamic).dark, isTrue);

    actionSheet(inside, [SheetAction('Acción', CupertinoIcons.pin, () {})]);
    await settle(tester, 6);
    expect(TxDark.isScoped(tester.element(find.text('Acción'))), isFalse);
    await clear(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('diálogos y hojas con vidrio líquido se leen', (tester) async {
    configure(tester, dark: false);
    final theme = Tx.theme(liquidGlass: true);
    expect(theme.dialogTheme.backgroundColor!.a, greaterThan(.85));
    expect(theme.popupMenuTheme.color!.a, greaterThan(.85));
    late BuildContext ctx;
    await tester.pumpWidget(app(Builder(builder: (c) {
      ctx = c;
      return const Scaffold(body: SizedBox.expand());
    })));
    showDialog<void>(
      context: ctx,
      builder: (_) => TxAlertDialog(title: const Text('Título'), content: const TextField(), actions: [TextButton(onPressed: () {}, child: const Text('Ok'))]),
    );
    await settle(tester, 4);
    expect(tester.widget<LiquidGlassPane>(find.byType(LiquidGlassPane)).frosted, isTrue);
    Navigator.of(ctx).pop();
    await settle(tester, 4);
    prompt(ctx, 'Nombre');
    await settle(tester, 6);
    expect(tester.widget<Text>(find.text(tr('Guardar'))).style!.color, Colors.white);
    await clear(tester);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('editor, chat y visor en modo ${dark ? 'oscuro' : 'claro'}', (tester) async {
      configure(tester, dark: dark);
      final file = File('${dir.path}/clip.mp4')..writeAsBytesSync([0, 0, 0]);

      await tester.pumpWidget(app(MediaEditorScreen(
        items: [MediaEditItem(path: file.path, isVideo: true)],
        chat: ChatMediaOptions(caption: 'Comentario', editing: true),
        confirmLabel: 'Guardar',
      )));
      await settle(tester, 8);
      expect(find.byTooltip(tr('Vista temporal')), findsNothing);
      expect(find.text('Comentario'), findsOneWidget);
      for (final pane in tester.widgetList<LiquidGlassPane>(find.byType(LiquidGlassPane))) {
        expect(pane.dark, isTrue);
      }
      await clear(tester);

      final messages = [
        _video(1, body: 'Mira el video', mine: false),
        {'id': 2, 'conversation_id': 5, 'sender_id': 1, 'is_mine': true, 'body': 'Qué bueno', 'created_at': DateTime(2026, 12, 20, 10, 2).toIso8601String()},
        _video(3, w: 720, h: 1280),
      ];
      api.replaceClientForTesting(MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/conversations/5')) {
          return _ok({'id': 5, 'user': {'id': 2, 'display_name': 'Luis', 'username': 'luis'}});
        }
        if (path.endsWith('/conversations/5/messages')) {
          return _ok(req.url.queryParameters.containsKey('after') ? const [] : messages);
        }
        return _ok(path.endsWith('/shared') ? const [] : <String, dynamic>{});
      }));
      await tester.pumpWidget(app(const ChatScreen(conversationId: 5)));
      await settle(tester, 10);
      expect(find.byType(ChatVideoTile), findsWidgets);
      final last = tester.getRect(find.byType(ChatVideoTile).first);
      final field = tester.getRect(find.byType(TextField).first);
      expect(last.bottom, lessThanOrEqualTo(field.top));

      await tester.tap(find.byType(ChatVideoTile).first);
      await settle(tester, 8);
      expect(find.byType(ChatVideoViewer), findsOneWidget);
      expect(find.byTooltip(tr('Pausar')), findsOneWidget);
      await clear(tester);
      expect(tester.takeException(), isNull);
    });
  }
}

class _FakeVideo extends VideoPlayerPlatform {
  final players = <int, StreamController<VideoEvent>>{};
  final volumes = <int, double>{};
  final looping = <int, bool>{};
  final speeds = <int, double>{};
  final positions = <int, Duration>{};
  final playing = <int>{};
  var _next = 0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(DataSource dataSource) async {
    final id = ++_next;
    final c = StreamController<VideoEvent>();
    c.add(VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(seconds: 60), size: const Size(1280, 720)));
    players[id] = c;
    return id;
  }

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) => create(options.dataSource);

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => players[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    playing.remove(playerId);
    volumes.remove(playerId);
    looping.remove(playerId);
    players.remove(playerId)?.close();
  }

  @override
  Future<void> play(int playerId) async => playing.add(playerId);
  @override
  Future<void> pause(int playerId) async => playing.remove(playerId);
  @override
  Future<void> setLooping(int playerId, bool value) async => looping[playerId] = value;
  @override
  Future<void> setVolume(int playerId, double volume) async => volumes[playerId] = volume;
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async => speeds[playerId] = speed;
  @override
  Future<void> seekTo(int playerId, Duration position) async => positions[playerId] = position;
  @override
  Future<Duration> getPosition(int playerId) async => positions[playerId] ?? Duration.zero;
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Widget buildView(int playerId) => const DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFFE082), Color(0xFF80DEEA)])),
      );
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => buildView(options.playerId);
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
