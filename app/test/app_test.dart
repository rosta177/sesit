import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/app.dart';
import 'package:zapisnik/blocks/photo_block.dart';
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

    // Po založení se sešit rovnou otevře jako volná stránka.
    expect(find.text('Dílna'), findsOneWidget);
    await tester.tap(find.text('Psát'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Změřit vrtačku');
    await tester.pump(const Duration(seconds: 1));

    final nb = (await store.watchNotebooks().first).single;
    final blocks = await store.watchBlocks(nb.id).first;
    expect(blocks.single.text, 'Změřit vrtačku');
    expect(blocks.single.searchText, 'zmerit vrtacku');
    expect(blocks.single.data['x'], isA<num>());

    // S nástrojem T jde koš nad textem zmáčknout (dřív byl mimo plochu
    // bloku a klepnutí založilo nové textové pole).
    await tester.tap(find.byTooltip('Text: klepněte kamkoli do stránky'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(await store.watchBlocks(nb.id).first, isEmpty);
    await tester.tap(find.byTooltip('Zpět'));
    await tester.pumpAndSettle();
    expect(
      (await store.watchBlocks(nb.id).first).single.text,
      'Změřit vrtačku',
    );
  });

  testWidgets('pero píše do stránky, blízké tahy tvoří jeden zápis', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'A', color: 0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();

    Future<void> stroke(Offset from) async {
      final g = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await g.down(from);
      for (var i = 1; i <= 6; i++) {
        await g.moveTo(from + Offset(i * 6.0, i * 2.0));
      }
      await g.up();
      await tester.pump();
    }

    await stroke(const Offset(100, 200));
    await stroke(const Offset(160, 205)); // vedle: stejný zápis
    await stroke(const Offset(100, 900)); // daleko níž: nový zápis
    await tester.pump(const Duration(seconds: 2));
    final blocks = await store.watchBlocks(nb.id).first;
    final drawings = blocks.where((b) => b.type == BlockType.drawing).toList();
    expect(drawings, hasLength(2));
    final counts = [
      for (final d in drawings) (d.data['strokes'] as List).length,
    ]..sort();
    expect(counts, [1, 2]);
    expect(drawings.every((d) => d.data['page'] == true), isTrue);
  });

  testWidgets('obrázek se zvětší dvěma prsty', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'C', color: 0);
    final img = await store.createBlock(
      notebookId: nb.id,
      type: BlockType.photo,
      data: const {
        'media': 'web:x',
        'x': 100.0,
        'y': 100.0,
        'w': 400.0,
        'h': 300.0,
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(PhotoBlockView));
    final a = await tester.createGesture(
      kind: PointerDeviceKind.touch,
      pointer: 1,
    );
    final b = await tester.createGesture(
      kind: PointerDeviceKind.touch,
      pointer: 2,
    );
    await a.down(center - const Offset(40, 0));
    await b.down(center + const Offset(40, 0));
    await tester.pump();
    for (var i = 1; i <= 5; i++) {
      await a.moveTo(center - Offset(40.0 + i * 8, 0));
      await b.moveTo(center + Offset(40.0 + i * 8, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    final data = (await store.watchBlocks(nb.id).first)
        .firstWhere((x) => x.id == img.id)
        .data;
    expect((data['w'] as num), closeTo(400 * 2, 1));
    expect((data['h'] as num), closeTo(300 * 2, 1));
  });

  testWidgets('starší bloky pod sebou se rozmístí na stránku', (tester) async {
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'B', color: 0);
    await store.createBlock(
      notebookId: nb.id,
      type: BlockType.text,
      data: const {'text': 'první'},
    );
    await store.createBlock(
      notebookId: nb.id,
      type: BlockType.drawing,
      data: const {
        'height': 200.0,
        'strokes': [
          {
            'color': 0,
            'width': 2,
            'input': 'stylus',
            'points': [10, 10, 0.5, 0, 20, 20, 0.5, 8],
          },
        ],
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    final blocks = await store.watchBlocks(nb.id).first;
    final text = blocks.firstWhere((b) => b.type == BlockType.text);
    final drawing = blocks.firstWhere((b) => b.type == BlockType.drawing);
    expect(text.data['y'], isA<num>());
    expect(drawing.data['page'], isTrue);
    final firstPoint =
        (drawing.data['strokes'] as List).first['points'] as List;
    expect(firstPoint[1], greaterThan((text.data['y'] as num) + 10));
    expect(find.text('první'), findsOneWidget);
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

  testWidgets('rostoucí tabulka posune obsah pod sebou a Zpět to vrátí', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'T', color: 0);
    await store.createBlock(
      notebookId: nb.id,
      type: BlockType.table,
      data: const {'x': 24.0, 'y': 40.0, 'rows': 2, 'cols': 2, 'cells': {}},
    );
    final text = await store.createBlock(
      notebookId: nb.id,
      type: BlockType.text,
      data: const {'x': 24.0, 'y': 400.0, 'w': 700.0, 'text': 'pod tabulkou'},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('T').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Akce tabulky'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přidat řádek'));
    await tester.pumpAndSettle();
    var blocks = await store.watchBlocks(nb.id).first;
    var y = (blocks.firstWhere((b) => b.id == text.id).data['y'] as num)
        .toDouble();
    expect(y, closeTo(400 + 40 * 1.4, 0.5));

    await tester.tap(find.byTooltip('Zpět'));
    await tester.pumpAndSettle();
    blocks = await store.watchBlocks(nb.id).first;
    y = (blocks.firstWhere((b) => b.id == text.id).data['y'] as num).toDouble();
    expect(y, 400);
    final table = blocks.firstWhere((b) => b.type == BlockType.table);
    expect(table.data['rows'], 2);
  });

  testWidgets('ve velké tabulce jde upravit i buňka dole', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'T', color: 0);
    await store.createBlock(
      notebookId: nb.id,
      type: BlockType.text,
      data: const {'x': 24.0, 'y': 40.0, 'w': 700.0, 'text': 'nahoře'},
    );
    await store.createBlock(
      notebookId: nb.id,
      type: BlockType.table,
      data: {
        'x': 24.0,
        'y': 120.0,
        'rows': 60,
        'cols': 2,
        'cells': {for (var r = 1; r <= 60; r++) 'A$r': 'r$r'},
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('T').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Text: klepněte kamkoli do stránky'));
    await tester.pumpAndSettle();
    for (final r in [3, 40, 58]) {
      await tester.scrollUntilVisible(
        find.text('r$r'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('r$r'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) => w is TextField && w.controller?.text == 'r$r',
        ),
        findsOneWidget,
        reason: 'buňka A$r se má dát upravit',
      );
    }
    final blocks = await store.watchBlocks(nb.id).first;
    expect(blocks.length, 2, reason: 'klepnutí nesmí založit nový text');
  });

  testWidgets('kresba v obrázku se hýbe s ním a smaže se s ním', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'N', color: 0);
    await store.createBlock(
      notebookId: nb.id,
      type: BlockType.photo,
      data: const {
        'sketch': true,
        'x': 100.0,
        'y': 300.0,
        'w': 400.0,
        'h': 300.0,
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('N'));
    await tester.pumpAndSettle();

    final frame = tester.getRect(find.byType(PhotoBlockView));
    Future<void> stroke(Offset from) async {
      final g = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await g.down(from);
      for (var i = 1; i <= 6; i++) {
        await g.moveTo(from + Offset(i * 6.0, i * 2.0));
      }
      await g.up();
      await tester.pump();
    }

    await stroke(frame.center); // do náčrtku
    await stroke(frame.bottomLeft + const Offset(0, 200)); // mimo
    await tester.pump(const Duration(seconds: 2));
    var drawings = (await store.watchBlocks(nb.id).first)
        .where((b) => b.type == BlockType.drawing)
        .toList();
    expect(drawings, hasLength(2));
    final inFrame = drawings.singleWhere((d) => d.data['frame'] != null);
    double firstX(Block d) =>
        ((((d.data['strokes'] as List).first as Map)['points'] as List).first
                as num)
            .toDouble();
    final x0 = firstX(inFrame);
    final outside = drawings.singleWhere((d) => d.data['frame'] == null);
    final outX = firstX(outside);

    // Přesunout náčrtek o 100 doprava úchytem (nástroj T).
    await tester.tap(find.byTooltip('Text: klepněte kamkoli do stránky'));
    await tester.pumpAndSettle();
    final scale = frame.width / 400;
    await tester.drag(find.text('Přesunout'), Offset(100 * scale, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    drawings = (await store.watchBlocks(nb.id).first)
        .where((b) => b.type == BlockType.drawing)
        .toList();
    expect(
      firstX(drawings.singleWhere((d) => d.data['frame'] != null)),
      closeTo(x0 + 100, 2),
    );
    expect(
      firstX(drawings.singleWhere((d) => d.data['frame'] == null)),
      outX,
      reason: 'kresba mimo náčrtek zůstane',
    );

    // Smazat náčrtek: kresba v něm zmizí, Zpět ji vrátí.
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    drawings = (await store.watchBlocks(nb.id).first)
        .where((b) => b.type == BlockType.drawing)
        .toList();
    expect(drawings, hasLength(1));
    await tester.tap(find.byTooltip('Zpět'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    final blocks = await store.watchBlocks(nb.id).first;
    expect(blocks.where((b) => b.type == BlockType.photo), hasLength(1));
    expect(blocks.where((b) => b.type == BlockType.drawing), hasLength(2));
  });

  testWidgets('na telefonu kreslí prst, dva prsty posouvají', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'P', color: 0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('P'));
    await tester.pumpAndSettle();
    Future<int> strokes() async {
      await tester.pump(const Duration(seconds: 1));
      final bl = await store.watchBlocks(nb.id).first;
      return bl
          .where((b) => b.type == BlockType.drawing)
          .fold<int>(0, (n, b) => n + (b.data['strokes'] as List).length);
    }

    final g = await tester.createGesture(kind: PointerDeviceKind.touch);
    await g.down(const Offset(100, 300));
    for (var i = 1; i <= 6; i++) {
      await g.moveTo(Offset(100 + i * 8.0, 300 + i * 3.0));
    }
    await g.up();
    await tester.pump();
    expect(await strokes(), 1, reason: 'prst kreslí');

    final a = await tester.createGesture(
      kind: PointerDeviceKind.touch,
      pointer: 7,
    );
    final b = await tester.createGesture(
      kind: PointerDeviceKind.touch,
      pointer: 8,
    );
    await a.down(const Offset(150, 500));
    await a.moveTo(const Offset(150, 495));
    await b.down(const Offset(250, 500));
    for (var i = 1; i <= 5; i++) {
      await a.moveTo(Offset(150, 495 - i * 20.0));
      await b.moveTo(Offset(250, 500 - i * 20.0));
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(await strokes(), 1, reason: 'dva prsty nekreslí');
  });

  testWidgets('laso udělá z kresby obrázek, Rámeček vloží prázdný', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = LocalStore.inMemory();
    final nb = await store.createNotebook(title: 'L', color: 0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('L'));
    await tester.pumpAndSettle();

    Future<void> path(List<Offset> pts) async {
      final g = await tester.createGesture(kind: PointerDeviceKind.stylus);
      await g.down(pts.first);
      for (final p in pts.skip(1)) {
        await g.moveTo(p);
      }
      await g.up();
      await tester.pump();
    }

    await path([
      for (var i = 0; i < 8; i++) Offset(200 + i * 8.0, 300 + i * 4.0),
    ]);
    await path([
      for (var i = 0; i < 8; i++) Offset(300 + i * 4.0, 320 - i * 3.0),
    ]);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byIcon(Icons.highlight_alt));
    await tester.pumpAndSettle();
    await path(const [
      Offset(150, 250),
      Offset(400, 250),
      Offset(400, 400),
      Offset(150, 400),
      Offset(150, 255),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Udělat obrázek'), findsOneWidget);
    await tester.tap(find.text('Udělat obrázek'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    var blocks = await store.watchBlocks(nb.id).first;
    final frame = blocks.singleWhere((b) => b.type == BlockType.photo);
    expect(frame.data['sketch'], true);
    final drawings = blocks.where((b) => b.type == BlockType.drawing).toList();
    expect(drawings, hasLength(1));
    expect(drawings.single.data['frame'], frame.id);
    expect((drawings.single.data['strokes'] as List), hasLength(2));

    await tester.tap(find.text('Rámeček'));
    await tester.pumpAndSettle();
    blocks = await store.watchBlocks(nb.id).first;
    expect(blocks.where((b) => b.type == BlockType.photo), hasLength(2));
  });
}
