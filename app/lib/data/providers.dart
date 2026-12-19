import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_store.dart';
import 'repositories.dart';

/// Úložiště se nastaví v `main()` přes `overrideWithValue`.
final localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError('LocalStore není nastavený'),
);

final notebookRepositoryProvider = Provider<NotebookRepository>(
  (ref) => ref.watch(localStoreProvider),
);

final blockRepositoryProvider = Provider<BlockRepository>(
  (ref) => ref.watch(localStoreProvider),
);

final notebooksProvider = StreamProvider<List<Notebook>>(
  (ref) => ref.watch(notebookRepositoryProvider).watchNotebooks(),
);

final notebookProvider = Provider.family<Notebook?, String>((ref, id) {
  final list = ref.watch(notebooksProvider).value ?? const [];
  for (final n in list) {
    if (n.id == id) return n;
  }
  return null;
});

final blocksProvider = StreamProvider.family<List<Block>, String>(
  (ref, notebookId) =>
      ref.watch(blockRepositoryProvider).watchBlocks(notebookId),
);
