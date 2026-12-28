import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trevix/core/api.dart';
import 'package:trevix/core/paged.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/widgets/paged_view.dart';

Map<String, dynamic> _post(int id) => {
      'id': id,
      'body': 'Post $id',
      'created_at': DateTime(2026).toIso8601String(),
      'user': {'id': 2, 'display_name': 'Ana', 'username': 'ana'},
    };

http.Response _page(List<int> ids, {int? next}) => http.Response(
      jsonEncode({
        'ok': true,
        'data': [for (final id in ids) _post(id)],
        'meta': {
          if (next != null) 'next': {'page': next},
        },
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  void serve(Future<http.Response> Function(http.Request) handler) {
    final previous = api.replaceClientForTesting(MockClient(handler));
    addTearDown(() => api.replaceClientForTesting(previous));
  }

  test('conserva la caché si el usuario ya se desplazó', () async {
    serve((_) async => _page([10, 11, 1], next: 2));
    final paged = Paged<Post>('feed', Post.fromJson, smooth: true, keepCached: () => true);
    addTearDown(paged.dispose);
    paged.seed([_post(1), _post(2)]);
    await paged.refresh();
    expect(paged.items.map((p) => p.id), [1, 2]);
    expect(paged.heldCount, 2);
    expect(paged.hasMore, isTrue);

    paged.showHeld();
    expect(paged.items.map((p) => p.id), [10, 11, 1]);
    expect(paged.hasHeld, isFalse);
  });

  test('reemplaza la caché si el usuario sigue arriba', () async {
    serve((_) async => _page([10]));
    final paged = Paged<Post>('feed', Post.fromJson, smooth: true, keepCached: () => false);
    addTearDown(paged.dispose);
    paged.seed([_post(1)]);
    await paged.refresh();
    expect(paged.items.map((p) => p.id), [10]);
    expect(paged.hasHeld, isFalse);
  });

  test('encadena páginas repetidas sin reconstruir al empezar', () async {
    serve((req) async => switch (req.url.queryParameters['page']) {
          '2' => _page([1, 2, 3], next: 3),
          '3' => _page([4, 5, 6, 7, 8]),
          _ => _page([1, 2], next: 2),
        });
    final paged = Paged<Post>('feed', Post.fromJson, smooth: true);
    addTearDown(paged.dispose);
    await paged.refresh();
    var changes = 0;
    paged.addListener(() => changes++);
    final load = paged.loadMore();
    expect(changes, 0);
    await load;
    expect(changes, 1);
    expect(paged.items.map((p) => p.id), [1, 2, 3, 4, 5, 6, 7, 8]);
  });

  testWidgets('pide la siguiente página con anticipación y conserva las tarjetas', (tester) async {
    var pages = 0;
    serve((req) async {
      pages++;
      return pages == 1 ? _page([for (var i = 1; i <= 12; i++) i], next: 2) : _page([for (var i = 13; i <= 24; i++) i]);
    });
    final paged = Paged<Post>('feed', Post.fromJson, smooth: true);
    final scroll = ScrollController();
    addTearDown(paged.dispose);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PagedView<Post>(
          paged: paged,
          controller: scroll,
          prefetchScreens: 3,
          cacheExtent: 1200,
          itemBuilder: (_, post, __) => _Card(post.id),
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    scroll.jumpTo(scroll.position.maxScrollExtent - 1200);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(pages, 2);

    final before = tester.state<_CardState>(find.byType(_Card).first);
    final id = before.widget.id;
    paged.insert(Post.fromJson(_post(100)));
    await tester.pump();
    final after = tester.stateList<_CardState>(find.byType(_Card, skipOffstage: false)).firstWhere((s) => s.widget.id == id);
    expect(identical(before, after), isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}

class _Card extends StatefulWidget {
  const _Card(this.id);
  final int id;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  @override
  Widget build(BuildContext context) => SizedBox(height: 300, child: Text('${widget.id}'));
}
