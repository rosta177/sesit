import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/app.dart';
import 'package:zapisnik/data/local_store.dart';
import 'package:zapisnik/data/providers.dart';
import 'package:zapisnik/ink/ink_canvas.dart';
import 'package:zapisnik/ink/ink_controller.dart';

void main() {
  testWidgets('založení sešitu a textového bloku', (tester) async {
    final store = LocalStore.inMemory();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Zatím žádný sešit. Založte první.'), findsOneWidget);

    await tester.tap(find.text('Nový sešit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dílna');
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();

    // Po založení se sešit rovnou otevře.
    expect(find.text('Dílna'), findsOneWidget);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Změřit vrtačku');
    await tester.pump(const Duration(seconds: 1));

    final nb = (await store.watchNotebooks().first).single;
    final blocks = await store.watchBlocks(nb.id).first;
    expect(blocks.single.text, 'Změřit vrtačku');
    expect(blocks.single.searchText, 'zmerit vrtacku');
  });

  testWidgets('kresba si drží papír i po změně papíru sešitu', (tester) async {
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(
      title: 'A',
      color: 0,
      paper: Paper.grid,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kresba'));
    await tester.pumpAndSettle();
    await store.updateNotebook(nb.copyWith(paper: Paper.plain));
    await tester.pumpAndSettle();
    final block = (await store.watchBlocks(nb.id).first).single;
    expect(block.data['paper'], 'grid');
    expect(find.text('Čtverečkovaný'), findsOneWidget);
  });

  testWidgets('pero kreslí, prst po peru už ne', (tester) async {
    final ink = InkController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InkCanvas(controller: ink, paper: Paper.grid),
        ),
      ),
    );

    final pen = await tester.createGesture(kind: PointerDeviceKind.stylus);
    await pen.down(const Offset(100, 100));
    for (var i = 1; i <= 10; i++) {
      await pen.moveTo(Offset(100 + i * 5, 100 + i * 3));
    }
    await pen.up();
    await tester.pump();
    expect(ink.strokes, hasLength(1));
    expect(ink.strokes.single.input, InkInput.stylus);
    expect(ink.strokes.single.points.length, greaterThan(5));

    final finger = await tester.createGesture(kind: PointerDeviceKind.touch);
    await finger.down(const Offset(200, 200));
    await finger.moveTo(const Offset(250, 250));
    await finger.up();
    await tester.pump();
    expect(ink.strokes, hasLength(1), reason: 'odmítnutí dlaně');

    final eraser = await tester.createGesture(
      kind: PointerDeviceKind.invertedStylus,
    );
    await eraser.down(const Offset(125, 115));
    await eraser.up();
    await tester.pump();
    expect(ink.strokes, isEmpty, reason: 'guma na peru maže tah');
  });
}
