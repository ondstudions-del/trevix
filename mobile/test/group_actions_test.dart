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
import 'package:trevix/core/i18n.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/l10n/en.dart';
import 'package:trevix/l10n/pt.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/messages/chat_bubble.dart';
import 'package:trevix/screens/messages/chat_screen.dart';
import 'package:trevix/screens/messages/group_screens.dart';
import 'package:trevix/widgets/common.dart';

http.Response _ok(Object? data, [Map<String, dynamic>? meta]) => http.Response(
      jsonEncode({'ok': true, 'data': data, 'meta': meta ?? {}}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _group({bool hide = false, int id = 8}) => {
      'id': id,
      'type': 'group',
      'group': {'title': 'Equipo', 'role': 'admin', 'is_admin': true, 'members_count': 3, 'hide_actions': hide},
    };

Map<String, dynamic> _system(int id, String code) => {
      'id': id,
      'conversation_id': 8,
      'sender_id': 2,
      'kind': 'system',
      'system_code': code,
      'system_text': 'Aviso $id',
      'body': code,
      'created_at': DateTime(2026, 12, 20, 10, id).toIso8601String(),
    };

void main() {
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('trevix-group-actions');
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

  Future<void> settle(WidgetTester tester, [int rounds = 6]) async {
    for (var i = 0; i < rounds; i++) {
      for (var io = 0; io < 3; io++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
        await tester.pump(const Duration(milliseconds: 30));
      }
    }
  }

  Future<void> nextPoll(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await settle(tester, 8);
  }

  test('solo las acciones del grupo se pueden ocultar', () {
    for (final code in ['group:add', 'group:join', 'theme', 'wallpaper', 'bubble_style', 'disappear:3600']) {
      expect(Message.fromJson(_system(1, code)).isGroupAction, isTrue, reason: code);
    }
    for (final code in ['e2ee:on', 'key:4', 'call:missed', 'pet:active']) {
      expect(Message.fromJson(_system(1, code)).isGroupAction, isFalse, reason: code);
    }
    expect(Message.fromJson({'id': 1, 'body': 'theme'}).isGroupAction, isFalse);
    expect(GroupInfo.fromJson({'title': 'x'}).hideActions, isFalse);
    expect(Conversation.fromJson(_group(hide: true)).group!.hideActions, isTrue);
  });

  test('los textos de la opción están traducidos', () {
    for (final text in [
      'Mostrar acciones del grupo',
      'El chat avisa cuando alguien entra, sale o cambia los ajustes del grupo.',
      'Los avisos de entradas, salidas y cambios de ajustes quedan ocultos para todos.',
    ]) {
      expect(en.containsKey(text), isTrue, reason: text);
      expect(pt.containsKey(text), isTrue, reason: text);
    }
  });

  testWidgets('el interruptor de ajustes del grupo guarda la opción', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1100);
    addTearDown(tester.view.reset);
    Map<String, dynamic>? sent;
    api.replaceClientForTesting(MockClient((req) async {
      if (req.url.path.endsWith('/groups/8')) {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return _ok({'conversation': _group(hide: true)});
      }
      return _ok(<String, dynamic>{});
    }));
    await tester.pumpWidget(app(GroupEditScreen(conversation: Conversation.fromJson(_group()))));
    await settle(tester, 2);
    expect(find.text('Mostrar acciones del grupo'), findsOneWidget);
    final toggle = find.byType(TxSwitch).last;
    expect(tester.widget<TxSwitch>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pump();
    expect(tester.widget<TxSwitch>(toggle).value, isFalse);
    expect(find.text('Los avisos de entradas, salidas y cambios de ajustes quedan ocultos para todos.'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await settle(tester, 2);
    expect(sent?['hide_actions'], isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('el chat abierto oculta y vuelve a mostrar las acciones', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    var hide = false;
    var actionId = 3;
    var conversationLoads = 0;
    final messages = [
      {'id': 1, 'conversation_id': 8, 'sender_id': 2, 'body': 'Hola a todos', 'created_at': DateTime(2026, 12, 20, 10, 1).toIso8601String()},
      _system(2, 'group:add'),
      _system(3, 'wallpaper'),
      _system(4, 'e2ee:on'),
    ];
    api.replaceClientForTesting(MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/conversations/8')) {
        conversationLoads++;
        return _ok(_group(hide: hide));
      }
      if (path.endsWith('/conversations/8/messages')) {
        if (req.url.queryParameters.containsKey('after')) {
          return _ok(const [], {'hide_actions': hide, 'group_action_id': actionId});
        }
        return _ok(hide ? messages.where((m) => !Message.fromJson(m).isGroupAction).toList() : messages);
      }
      return _ok(path.endsWith('/shared') ? const [] : <String, dynamic>{});
    }));
    await tester.pumpWidget(app(const ChatScreen(conversationId: 8)));
    await settle(tester, 10);
    await nextPoll(tester);
    expect(find.byType(SystemNote), findsNWidgets(3));

    hide = true;
    await nextPoll(tester);
    expect(find.byType(SystemNote), findsOneWidget, reason: 'solo queda el aviso de cifrado');

    final before = conversationLoads;
    actionId = 5;
    await nextPoll(tester);
    expect(conversationLoads, greaterThan(before), reason: 'una acción oculta refresca los datos del grupo');
    expect(find.byType(SystemNote), findsOneWidget);

    hide = false;
    await nextPoll(tester);
    expect(find.byType(SystemNote), findsNWidgets(3));

    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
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
