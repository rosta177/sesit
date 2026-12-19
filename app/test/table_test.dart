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

    await tester.tap(find.text('Řádek'));
    await tester.pump();
    expect(saved?['rows'], 4);
    expect(find.text('4'), findsOneWidget, reason: 'záhlaví nového řádku');
  });
}
