import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/blocks/table_block.dart';

void main() {
  testWidgets('tabulka spočítá vzorec a přidá řádek', (tester) async {
    Map<String, Object?>? saved;
    var block = Block(
      id: 't',
      notebookId: 'n',
      type: BlockType.table,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      data: const {
        'rows': 3,
        'cols': 2,
        'cells': {'A1': '10', 'A2': '2,5', 'A3': '=SUMA(A1:A2)'},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TableBlockView(
              block: block,
              onChanged: (d) => setState(() {
                saved = d;
                block = block.copyWith(data: d);
              }),
            ),
          ),
        ),
      ),
    );
    expect(find.text('12,5'), findsOneWidget);

    await tester.tap(find.byTooltip('Akce tabulky'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přidat řádek'));
    await tester.pump();
    expect(saved?['rows'], 4);
    expect(find.text('4'), findsOneWidget, reason: 'záhlaví nového řádku');
  });

  testWidgets('formát buňky a skrytí záhlaví', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var block = Block(
      id: 't',
      notebookId: 'n',
      type: BlockType.table,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      data: const {
        'rows': 2,
        'cols': 2,
        'cells': {'A1': '1234,5'},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TableBlockView(
              block: block,
              onChanged: (d) => setState(() => block = block.copyWith(data: d)),
            ),
          ),
        ),
      ),
    );
    await tester.longPress(find.text('1234,5').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kč'));
    await tester.pumpAndSettle();
    expect(find.text('1\u00a0234,50 Kč'), findsOneWidget);
    expect(block.data['fmt'], isNotEmpty);
    Navigator.of(tester.element(find.text('Kč'))).pop();
    await tester.pumpAndSettle();

    expect(find.text('A'), findsOneWidget);
    await tester.tap(find.byTooltip('Akce tabulky'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skrýt názvy sloupců a čísla řádků'));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsNothing);
    expect(find.text('A'), findsNothing);
  });

  testWidgets('do buňky jde psát i v posledním sloupci', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var block = Block(
      id: 't',
      notebookId: 'n',
      type: BlockType.table,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      data: const {
        'rows': 2,
        'cols': 3,
        'cells': {'C2': 'x'},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TableBlockView(
              block: block,
              onChanged: (d) => setState(() => block = block.copyWith(data: d)),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing, reason: 'pole jen při úpravě');
    await tester.tap(find.text('x'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '=2+3');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect((block.data['cells'] as Map)['C2'], '=2+3');
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('ve vzorci klepnutí na buňku vloží její adresu', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var block = Block(
      id: 't',
      notebookId: 'n',
      type: BlockType.table,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      data: const {
        'rows': 3,
        'cols': 2,
        'cells': {'A1': '10', 'A2': '7', 'B3': 'v'},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TableBlockView(
              block: block,
              onChanged: (d) => setState(() => block = block.copyWith(data: d)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('v'));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(TextField), '=');
    await tester.tap(find.text('7')); // nejdřív omylem A2
    await tester.pump();
    await tester.tap(find.text('10')); // klepnutí hned potom adresu nahradí
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '=A1');
    field.controller!.value = const TextEditingValue(
      text: '=A1+',
      selection: TextSelection.collapsed(offset: 4),
    );
    await tester.tap(find.text('7'));
    await tester.pump();
    expect(field.controller!.text, '=A1+A2');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pump();
    expect((block.data['cells'] as Map)['B3'], '=A1+A2');
    expect(find.text('17'), findsOneWidget);
  });

  testWidgets('tažením za úchyt se vzorec zkopíruje dolů', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var block = Block(
      id: 't',
      notebookId: 'n',
      type: BlockType.table,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      data: const {
        'rows': 4,
        'cols': 3,
        'cells': {
          'A1': '1',
          'B1': '2',
          'A2': '3',
          'B2': '4',
          'A3': '5',
          'B3': '6',
          'C1': '=A1*B1',
        },
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TableBlockView(
              block: block,
              onChanged: (d) => setState(() => block = block.copyWith(data: d)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('C1:4:3')));
    await tester.pump();
    await tester.pump();
    final handle = find.byKey(const ValueKey('fill-handle'));
    expect(handle, findsOneWidget);
    // Táhnout o dva řádky dolů.
    await tester.drag(handle, const Offset(0, 85));
    await tester.pumpAndSettle();
    final cells = block.data['cells'] as Map;
    expect(cells['C2'], '=A2*B2');
    expect(cells['C3'], '=A3*B3');
    expect(cells['C4'], isNull);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });
}
