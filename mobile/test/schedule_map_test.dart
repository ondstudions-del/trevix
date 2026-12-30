import 'dart:convert';
import 'dart:io';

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
import 'package:trevix/core/chat_presence.dart';
import 'package:trevix/core/format.dart';
import 'package:trevix/core/i18n.dart';
import 'package:trevix/core/location_share.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/l10n/en.dart';
import 'package:trevix/l10n/en_schedule_map.dart';
import 'package:trevix/l10n/pt.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/messages/chat_bubble.dart';
import 'package:trevix/screens/messages/chat_info_screen.dart';
import 'package:trevix/screens/messages/chat_location_map.dart';
import 'package:trevix/screens/messages/chat_style.dart';
import 'package:trevix/screens/post/scheduled_posts.dart';
import 'package:trevix/screens/settings/chat_settings_section.dart';
import 'package:trevix/widgets/group_invite_card.dart';
import 'package:trevix/widgets/post_music.dart';
import 'package:trevix/widgets/post_poll_card.dart';

http.Response _ok(Object? data) => http.Response(
      jsonEncode({'ok': true, 'data': data, 'meta': {}}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

final _user = {'id': 5, 'username': 'luis', 'display_name': 'Luis'};

void main() {
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('trevix-schedule-map');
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
  });

  tearDownAll(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  setUp(() {
    final previous = api.replaceClientForTesting(MockClient((_) async => _ok(const [])));
    addTearDown(() => api.replaceClientForTesting(previous));
  });

  Widget app(Widget home) {
    final state = AppState();
    state.me = Me.fromJson({'id': 1, 'name': 'Ana', 'username': 'ana', 'email': 'ana@example.com'});
    Lang.instance.choice = 'es';
    Lang.instance.code = 'es';
    return ChangeNotifierProvider<AppState>.value(value: state, child: MaterialApp(home: home));
  }

  Future<void> settle(WidgetTester tester, [int rounds = 4]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  void phone(WidgetTester tester, {bool dark = true, double height = 844}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(360, height);
    Tx.use(dark ? TxPalette.dark : TxPalette.light);
    addTearDown(() {
      tester.view.reset();
      Tx.use(TxPalette.dark);
      Appearance.instance.reduceMotion = false;
    });
  }

  Future<void> clear(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    await tester.pump(const Duration(seconds: 6));
    expect(tester.takeException(), isNull);
  }

  Widget bubble(Message m, {String style = 'classic'}) => Scaffold(
        body: ListView(children: [
          ChatBubble(message: m, palette: ChatPalette.of('trevix'), first: true, last: true, showTime: true, bubbleStyle: style, onLongPress: () {}),
        ]),
      );

  test('los textos están traducidos', () {
    for (final key in enScheduleMap.keys) {
      expect(en.containsKey(key), isTrue, reason: key);
      expect(pt.containsKey(key), isTrue, reason: key);
    }
  });

  test('última conexión y presencia', () {
    Lang.instance.code = 'es';
    final now = DateTime(2026, 12, 29, 18);
    expect(lastSeenLabel(DateTime(2026, 12, 29, 15, 45), now: now), 'últ. vez hoy a las 3:45 p. m.');
    expect(lastSeenLabel(DateTime(2026, 12, 28, 9, 5), now: now), 'últ. vez ayer a las 9:05 a. m.');
    expect(lastSeenLabel(DateTime(2026, 12, 1, 9), now: now), startsWith('últ. vez el 1 dic'));
    final c = Conversation.fromJson({
      'id': 3,
      'type': 'direct',
      'user': _user,
      'available': true,
      'online': false,
      'last_seen_at': DateTime.now().toUtc().toIso8601String(),
    });
    expect(c.online, isFalse);
    expect(ChatPresence.resolveOnline(isGroup: false, available: true, serverOnline: true), isTrue);
  });

  testWidgets('selector de programación', (tester) async {
    phone(tester);
    DateTime? picked;
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(onPressed: () async => picked = await pickSchedule(context), child: const Text('abrir')),
    )));
    await tester.tap(find.text('abrir'));
    await settle(tester);
    await tester.tap(find.text('En una semana'));
    await settle(tester, 2);
    await tester.tap(find.text('Programar'));
    await settle(tester);
    expect(picked!.difference(DateTime.now()).inDays, inInclusiveRange(6, 7));
    await clear(tester);
  });

  testWidgets('lista de programadas y publicar ahora', (tester) async {
    phone(tester, dark: false);
    final post = {'id': 9, 'user': _user, 'body': 'Hola mañana', 'created_at': DateTime.now().toIso8601String()};
    var published = false;
    api.replaceClientForTesting(MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/posts/scheduled')) {
        return _ok(published ? const [] : [
          {'post': post, 'scheduled_at': DateTime.now().add(const Duration(hours: 2)).toUtc().toIso8601String()},
        ]);
      }
      if (path.endsWith('/posts/scheduled/9/publish')) {
        published = true;
        return _ok(post);
      }
      return _ok(const []);
    }));
    await tester.pumpWidget(app(const Scaffold(body: ScheduledPostsSection())));
    await settle(tester);
    expect(find.text('Programadas'), findsOneWidget);
    await tester.tap(find.text('Hola mañana'));
    await settle(tester);
    expect(find.text('Cambiar fecha'), findsOneWidget);
    await tester.tap(find.text('Publicar ahora'));
    await settle(tester);
    await tester.tap(find.text('Publicar'));
    await settle(tester, 6);
    expect(published, isTrue);
    expect(find.text('Programadas'), findsNothing);
    await clear(tester);
  });

  testWidgets('encuesta animada', (tester) async {
    phone(tester);
    final ends = DateTime.now().add(const Duration(days: 2));
    var poll = PostPoll(options: [PollOption(id: 1, label: 'Playa'), PollOption(id: 2, label: 'Montaña')], endsAt: ends);
    await tester.pumpWidget(app(Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(60, 20, 16, 0),
        child: StatefulBuilder(
          builder: (context, setState) => PostPollCard(
            poll: poll,
            onVote: (o) => setState(() => poll = PostPoll(
                  options: [PollOption(id: 1, label: 'Playa', votes: 3, percent: 75), PollOption(id: 2, label: 'Montaña', votes: 1, percent: 25)],
                  total: 4,
                  endsAt: ends,
                  viewerVote: o.id,
                  showResults: true,
                )),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('Playa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('75%'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    await clear(tester);
  });

  for (final dark in [true, false]) {
    testWidgets('publicación de música ${dark ? 'oscura' : 'clara'}', (tester) async {
      phone(tester, dark: dark);
      final song = Song(id: 4, title: 'Noche de verano', genre: 'pop', genreLabel: 'Pop', duration: 185, clipStart: 0, clipEnd: 30, isExplicit: true);
      await tester.pumpWidget(app(Scaffold(
        body: SingleChildScrollView(
          child: PostMusicDeck(song: song, soundKey: 'feed:1', lyrics: 'Uno\nDos\nTres\nCuatro\nCinco'),
        ),
      )));
      await settle(tester, 2);
      expect(find.text('Noche de verano'), findsOneWidget);
      expect(find.text('Pop'), findsOneWidget);
      expect(find.text('3:05'), findsOneWidget);
      expect(find.text('Cinco'), findsNothing);
      await tester.tap(find.text('Ver más'));
      await settle(tester, 2);
      expect(find.text('Cinco'), findsOneWidget);
      await clear(tester);
    });
  }

  testWidgets('mapa en la información del chat', (tester) async {
    phone(tester, height: 2400);
    final conv = {'id': 3, 'type': 'direct', 'user': _user, 'available': true};
    api.replaceClientForTesting(MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/conversations/3')) return _ok(conv);
      if (path.endsWith('/conversations/3/location')) {
        return _ok({'location': {'lat': 4.6, 'lng': -74.08, 'place': 'Chapinero, Bogotá', 'updated_at': DateTime.now().toUtc().toIso8601String()}});
      }
      return _ok(const []);
    }));
    await tester.pumpWidget(app(ChatInfoScreen(conversation: Conversation.fromJson(conv))));
    await settle(tester);
    expect(find.text('UBICACIÓN'), findsOneWidget);
    expect(find.text('Chapinero, Bogotá'), findsOneWidget);
    await tester.tap(find.byType(LocationMap3D), warnIfMissed: false);
    await settle(tester);
    expect(find.byType(ChatLocationScreen), findsOneWidget);
    expect(find.text('Abrir en Mapas'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('ajustes del mapa piden consentimiento', (tester) async {
    phone(tester, height: 1600);
    var settings = <String, dynamic>{'map_audience': 'friends', 'map_consent': false, 'map_available': true};
    final sent = <Map<String, dynamic>>[];
    api.replaceClientForTesting(MockClient((req) async {
      if (req.url.path.endsWith('/me/chat-settings')) {
        if (req.method == 'PATCH') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          sent.add(body);
          settings = {...settings, ...body};
          if (settings['map_audience'] == 'nobody') settings['map_consent'] = false;
        }
        return _ok(settings);
      }
      return _ok(const []);
    }));
    await tester.pumpWidget(app(const Scaffold(body: SingleChildScrollView(child: ChatSettingsSection()))));
    await settle(tester);
    await tester.tap(find.text('Seguidores'));
    await settle(tester);
    expect(find.byType(LocationConsentSheet), findsOneWidget);
    expect(sent, isEmpty);
    await tester.tap(find.text('No mostrar').last);
    await settle(tester);
    expect(sent, isEmpty);
    await tester.tap(find.text('No mostrar'));
    await settle(tester);
    expect(sent.single['map_audience'], 'nobody');
    await clear(tester);
  });

  testWidgets('invitación de grupo en el chat', (tester) async {
    phone(tester);
    const code = 'abcdefgh23456789';
    const link = 'https://treviix.app/g.php?c=$code';
    GroupInviteCard.seed(code, {'id': 7, 'title': 'Viajeros', 'visibility': 'public', 'members_count': 12, 'state': 'none'});
    expect(GroupInviteCard.isOnlyLink(' $link '), isTrue);
    expect(GroupInviteCard.isOnlyLink('Mira $link'), isFalse);
    await tester.pumpWidget(app(bubble(Message.fromJson({'id': 1, 'conversation_id': 3, 'body': link, 'created_at': DateTime.now().toIso8601String()}))));
    await settle(tester, 2);
    expect(find.text('Viajeros'), findsOneWidget);
    expect(find.text('Unirse'), findsOneWidget);
    expect(find.textContaining('g.php', findRichText: true), findsNothing);
    await clear(tester);
  });

  testWidgets('foto del chat con su proporción', (tester) async {
    phone(tester);
    final png = File('${dir.path}/foto.png')
      ..writeAsBytesSync(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='));
    final m = Message.fromJson({
      'id': 2,
      'conversation_id': 3,
      'is_mine': true,
      'body': 'Mira esto',
      'image_url': 'https://x/foto.png',
      'image_width': 1600,
      'image_height': 800,
      'created_at': DateTime.now().toIso8601String(),
    })
      ..localPath = png.path;
    await tester.pumpWidget(app(bubble(m, style: 'pill')));
    await settle(tester, 2);
    final image = tester.getSize(find.byType(Image));
    expect(image.width / image.height, closeTo(2, .02));
    expect(tester.getSize(find.byType(ChatImage)).width, image.width);
    m
      ..pending = true
      ..uploadProgress = .5;
    await tester.pumpWidget(app(bubble(m)));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final tall = chatImageSize(.5, 300, const Size(360, 800));
    expect(tall.height, lessThanOrEqualTo(800 * .46 + .1));
    await clear(tester);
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
