import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/app.dart';
import 'package:zapisnik/data/local_store.dart';
import 'package:zapisnik/data/providers.dart';
import 'package:zapisnik/features/search/search_screen.dart';

Future<LocalStore> _seed() async {
  final store = LocalStore.inMemory();
  final a = await store.createNotebook(title: 'Dílna', color: 0xFFE53935);
  final b = await store.createNotebook(title: 'Zahrada', color: 0xFF43A047);
  await store.createBlock(
    notebookId: a.id,
    type: BlockType.text,
    data: const {'text': 'Objednat šrouby M8'},
  );
  await store.createBlock(
    notebookId: b.id,
    type: BlockType.text,
    data: const {'text': 'Zasadit rajčata'},
  );
  await store.createBlock(
    notebookId: b.id,
    type: BlockType.drawing,
    data: const {'recognizedText': 'Plán záhonů'},
  );
  return store;
}

Widget _app(LocalStore store) => ProviderScope(
  overrides: [localStoreProvider.overrideWithValue(store)],
  child: const ZapisnikApp(),
);

void main() {
  test('hledání bez diakritiky a po slovech', () async {
    final store = await _seed();
    final all = await store.watchAllBlocks().first;
    expect(searchBlocks(all, 'SROUBY'), hasLength(1));
    expect(searchBlocks(all, 'zahonu plan'), hasLength(1));
    expect(searchBlocks(all, 'rajčata šrouby'), isEmpty);
    expect(searchBlocks(all, '  '), isEmpty);
  });

  testWidgets('přehled ukáže bloky ze všech sešitů a otevře sešit', (
    tester,
  ) async {
    final store = await _seed();
    await tester.pumpWidget(_app(store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přehled'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Dnes'), findsOneWidget);
    expect(find.text('Objednat šrouby M8'), findsOneWidget);
    expect(find.text('Zasadit rajčata'), findsOneWidget);
    // Prázdná kresba se v přehledu nezobrazí.
    expect(find.text('Plán záhonů'), findsNothing);

    // Filtr na jeden sešit.
    await tester.tap(find.widgetWithText(FilterChip, 'Dílna'));
    await tester.pumpAndSettle();
    expect(find.text('Zasadit rajčata'), findsNothing);

    await tester.tap(find.text('Objednat šrouby M8'));
    await tester.pumpAndSettle();
    expect(find.text('Dílna'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
