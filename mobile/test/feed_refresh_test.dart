import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trevix/core/paged.dart';
import 'package:trevix/widgets/paged_view.dart';
import 'package:trevix/widgets/tx_refresh.dart';

class _FakePaged extends Paged<int> {
  _FakePaged(int count) : super('test', (_) => 0) {
    loaded = true;
    items.addAll(List.generate(count, (i) => i));
  }

  int refreshes = 0;
  Completer<void>? pending;

  @override
  Future<void> refresh() async {
    refreshes++;
    if (pending != null) await pending!.future;
  }
}

void main() {
  for (final count in [0, 30]) {
    for (final inset in [0.0, 100.0]) {
      testWidgets('actualizar lista con $count elementos e inicio $inset', (tester) async {
        final paged = _FakePaged(count);
        addTearDown(paged.dispose);
        var extra = 0;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: PagedView<int>(
              paged: paged,
              topInset: inset,
              empty: const SizedBox(height: 80, child: Text('Vacío')),
              onRefresh: () async => extra++,
              itemBuilder: (_, item, __) => SizedBox(height: 80, child: Text('Item $item')),
            ),
          ),
        ));
        await tester.pump();

        // Un tirón corto no actualiza.
        var g = await tester.startGesture(const Offset(200, 200));
        for (var i = 0; i < 3; i++) {
          await g.moveBy(const Offset(0, 10));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        await tester.pumpAndSettle();
        expect(paged.refreshes, 0);

        paged.pending = Completer<void>();
        g = await tester.startGesture(const Offset(200, 200));
        for (var i = 0; i < 20; i++) {
          await g.moveBy(const Offset(0, 20));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(find.byType(TxRefreshMark), findsOneWidget);
        expect(tester.getCenter(find.byType(TxRefreshMark)).dy, greaterThan(inset));
        await g.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(paged.refreshes, 1);
        expect(extra, 1);

        paged.pending!.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
