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
import 'package:trevix/core/i18n.dart';
import 'package:trevix/core/session.dart';
import 'package:trevix/l10n/en.dart';
import 'package:trevix/l10n/en_group_deletion.dart';
import 'package:trevix/l10n/pt.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/admin/admin_group_deletions_screen.dart';
import 'package:trevix/screens/messages/chat_info_screen.dart';

http.Response _ok(Object? data, [Map<String, dynamic>? meta]) => http.Response(
      jsonEncode({'ok': true, 'data': data, 'meta': meta ?? {}}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _group(String role) => {
      'id': 8,
      'type': 'group',
      'group': {'title': 'Equipo', 'role': role, 'is_admin': true, 'members_count': 3},
    };

final _user = {'id': 5, 'username': 'luis', 'display_name': 'Luis'};

final _review = {
  'id': 3,
  'group_id': 8,
  'title': 'Equipo',
  'description': 'Un grupo',
  'members_count': 12,
  'staff_count': 1,
  'status': 'pending',
  'requester': _user,
  'created_at': DateTime(2026, 12, 20).toIso8601String(),
  'staff': [
    {..._user, 'group_role': 'owner', 'status': 'active', 'can_act': true},
  ],
  'counts': {'messages': 2, 'media': 1, 'encrypted': 0},
};

void main() {
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('trevix-group-deletion');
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

  test('los textos están traducidos', () {
    for (final key in enGroupDeletion.keys) {
      expect(en.containsKey(key), isTrue, reason: key);
      expect(pt.containsKey(key), isTrue, reason: key);
    }
  });

  for (final role in ['owner', 'admin']) {
    testWidgets('eliminar grupo para $role', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 3000);
      addTearDown(tester.view.reset);
      var deleted = false;
      api.replaceClientForTesting(MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/conversations/8')) return _ok(_group(role));
        if (path.endsWith('/groups/8') && req.method == 'DELETE') {
          deleted = true;
          return _ok({'message': 'En revisión'});
        }
        return _ok(const []);
      }));
      ChatInfoResult? result;
      await tester.pumpWidget(app(Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<ChatInfoResult>(
              MaterialPageRoute(builder: (_) => ChatInfoScreen(conversation: Conversation.fromJson(_group(role)))),
            );
          },
          child: const Text('abrir'),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await settle(tester);
      if (role == 'owner') {
        await tester.tap(find.text('Eliminar grupo'));
        await settle(tester);
        await tester.tap(find.text('Eliminar grupo').last);
        await settle(tester, 6);
        expect(deleted, isTrue);
        expect(result?.left, isTrue);
      } else {
        expect(find.text('Salir del grupo'), findsOneWidget);
        expect(find.text('Eliminar grupo'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('el administrador revisa y aplica una restricción parcial', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1600);
    addTearDown(tester.view.reset);
    Map<String, dynamic>? sent;
    api.replaceClientForTesting(MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/admin/group-deletions')) return _ok([_review]);
      if (path.endsWith('/admin/group-deletions/3')) return _ok(_review);
      if (path.endsWith('/messages')) {
        return _ok([
          {'id': 2, 'sender': _user, 'body': 'Hola grupo', 'created_at': DateTime(2026, 12, 20).toIso8601String()},
          {
            'id': 1,
            'sender': _user,
            'body': '',
            'media': {'url': 'https://x/v.mp4', 'mime': 'video/mp4', 'kind': 'video', 'auth': false},
            'created_at': DateTime(2026, 12, 19).toIso8601String(),
          },
        ], {'before': null});
      }
      if (path.endsWith('/resolve')) {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return _ok({'message': 'Listo'});
      }
      return _ok(const []);
    }));
    await tester.pumpWidget(app(const AdminGroupDeletionsScreen()));
    await settle(tester);
    await tester.tap(find.text('Equipo'));
    await settle(tester, 6);
    expect(find.text('Hola grupo'), findsOneWidget);
    expect(find.text('Reproducir video'), findsOneWidget);

    await tester.tap(find.text('Tomar decisión'));
    await settle(tester);
    await tester.tap(find.text('Restricción parcial'));
    await settle(tester, 2);
    await tester.tap(find.text('Contenido explícito'));
    await settle(tester, 2);
    await tester.enterText(find.byType(TextField).last, 'Compartieron contenido explícito');
    await tester.pump();
    await tester.ensureVisible(find.text('Eliminar grupo'));
    await tester.tap(find.text('Eliminar grupo'));
    await settle(tester);
    await tester.tap(find.text('Confirmar'));
    await settle(tester, 6);

    expect(sent?['decision'], 'restrict');
    expect(sent?['category'], 'explicit');
    expect(sent?['hours'], 7 * 24);
    expect(sent?['parts'], containsAll(['posts', 'stories', 'messages']));
    expect(find.byType(GroupDeletionReviewScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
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
