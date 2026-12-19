import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ink/handwriting.dart';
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

/// Převod rukopisu, jeden pro celou aplikaci.
final handwritingProvider = Provider<HandwritingRecognizer>((ref) {
  final r = HandwritingRecognizer();
  ref.onDispose(r.dispose);
  return r;
});

/// Nástroj pera v sešitu: barva a tloušťka.
class InkTool {
  const InkTool({this.color = 0xFF1A1A1A, this.width = 2.5});
  final int color;
  final double width;
}

final inkToolProvider = NotifierProvider<InkToolNotifier, InkTool>(
  InkToolNotifier.new,
);

class InkToolNotifier extends Notifier<InkTool> {
  @override
  InkTool build() => const InkTool();
  void setColor(int c) => state = InkTool(color: c, width: state.width);
  void setWidth(double w) => state = InkTool(color: state.color, width: w);
}
