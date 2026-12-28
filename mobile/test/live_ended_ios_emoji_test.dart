import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trevix/core/api.dart';
import 'package:trevix/core/deeplinks.dart';
import 'package:trevix/screens/livekit/livekit_room_screen.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/appearance.dart';
import 'package:trevix/core/i18n.dart';
import 'package:trevix/core/livekit_nav.dart';
import 'package:trevix/core/theme.dart';
import 'package:trevix/core/twemoji.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/messages/chat_bubble.dart';
import 'package:trevix/widgets/emoji_text.dart';
import 'package:trevix/widgets/rich_body.dart';
import 'package:trevix/widgets/twemoji_emoji.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('iOS muestra los PNG de TREVIX en mensajes y reacciones', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.runAsync(() => TwemojiCatalog.ensureLoaded());
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            const RichBody('Estamos renovando TREVIX!! 🫢', onlyLinks: true, style: TextStyle(fontSize: 16)),
            const TxEmojiText('Respuesta ❤️'),
            for (final e in ['❤️', '😂', '😮', '😢', '😡', '👍'])
              ReactionOption(emoji: e, onTap: () {}),
          ]),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(TwemojiEmoji), findsNWidgets(8));
      final images = tester.widgetList<RawImage>(
        find.descendant(of: find.byType(TwemojiEmoji), matching: find.byType(RawImage)),
      );
      expect(images.where((i) => i.image != null), hasLength(8));
      expect(Tx.emojiFallback, isNot(contains('Twemoji')));
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final dark in [false, true]) {
    for (final glass in [false, true]) {
      testWidgets('aviso de live terminado dark=$dark glass=$glass', (tester) async {
        Tx.use(dark ? TxPalette.dark : TxPalette.light);
        final previous = Appearance.instance.liquidGlass;
        Appearance.instance.liquidGlass = glass;
        addTearDown(() {
          Tx.use(TxPalette.dark);
          Appearance.instance.liquidGlass = previous;
        });
        final host = User.fromJson({'id': 3, 'username': 'gmradio', 'display_name': 'G&M RADIO'});
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showEndedLiveDialog(context, host: host),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        expect(find.text(tr('El live ha terminado')), findsOneWidget);
        expect(find.text('@gmradio'), findsOneWidget);
        expect(find.text(tr('Ver perfil')), findsOneWidget);
        await tester.tap(find.text(tr('Cerrar')));
        await tester.pumpAndSettle();
        expect(find.text(tr('El live ha terminado')), findsNothing);
      });
    }
  }

  for (final scenario in ['active', 'ended', 'ends while joining', 'missing', 'blocked']) {
    testWidgets('abrir live desde notificación: $scenario', (tester) async {
      final host = {'id': 3, 'username': 'gmradio', 'display_name': 'G&M RADIO'};
      var ended = scenario == 'ended';
      var joins = 0;
      http.Response ok(Object data) => http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json'});
      http.Response fail(int status, String message) => http.Response(
          jsonEncode({'ok': false, 'error': {'code': 'error', 'message': message}}), status,
          headers: {'content-type': 'application/json'});
      final client = MockClient((req) async {
        final path = req.url.path;
        if (path.endsWith('/token')) {
          joins++;
          if (scenario == 'ends while joining') {
            ended = true;
            return fail(410, 'Esta sesión ya terminó.');
          }
          return ok({'url': 'wss://example.invalid', 'token': 'test', 'session': {
            'id': 8, 'kind': 'live', 'status': 'active', 'host': host,
          }});
        }
        if (path.contains('/sessions/8')) {
          if (scenario == 'missing') return fail(404, 'Esta sesión no existe.');
          if (scenario == 'blocked') return fail(403, 'No tienes acceso a esta sesión.');
          return ok({'id': 8, 'kind': 'live', 'status': ended ? 'ended' : 'active', 'host': host});
        }
        if (path.endsWith('/users/gmradio')) return ok(host);
        return fail(404, 'No encontrado');
      });
      final previous = Api.instance.replaceClientForTesting(client);
      addTearDown(() {
        Api.instance.replaceClientForTesting(previous);
        client.close();
      });
      final key = GlobalKey<NavigatorState>();
      final observer = _LiveObserver(key);
      await tester.pumpWidget(MaterialApp(
        navigatorKey: key,
        navigatorObservers: [observer],
        home: const Scaffold(body: Text('Inicio')),
      ));
      final context = key.currentState!.overlay!.context;
      expect(DeepLinks.open(context, Uri.parse('trevix://open/livekit-live.php?id=8&u=gmradio')), isTrue);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      if (scenario == 'active') {
        expect(joins, 1);
        expect(observer.openedLive, isTrue);
        expect(find.text(tr('El live ha terminado')), findsNothing);
      } else if (scenario == 'blocked') {
        expect(joins, 0);
        expect(observer.openedLive, isFalse);
        expect(find.text(tr('El live ha terminado')), findsNothing);
        expect(find.text('No tienes acceso a esta sesión.'), findsOneWidget);
      } else {
        expect(joins, scenario == 'ends while joining' ? 1 : 0);
        expect(observer.openedLive, isFalse);
        expect(find.text(tr('El live ha terminado')), findsOneWidget);
        expect(find.text('@gmradio'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}

class _LiveObserver extends NavigatorObserver {
  _LiveObserver(this.key);
  final GlobalKey<NavigatorState> key;
  bool openedLive = false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is CupertinoPageRoute) {
      final context = key.currentContext;
      if (context != null && route.builder(context) is LiveKitRoomScreen) {
        openedLive = true;
        // No conecta con un servidor real durante la prueba.
        scheduleMicrotask(() => key.currentState?.removeRoute(route));
      }
    }
  }
}
