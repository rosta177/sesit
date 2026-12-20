import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ink/handwriting.dart';
import '../ink/ink_controller.dart';
import 'local_store.dart';
import 'media_store.dart';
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
  const InkTool({
    this.color = 0xFF1A1A1A,
    this.width = 2.5,
    this.tool = DrawTool.pen,
  });
  final int color;
  final double width;
  final DrawTool tool;

  InkTool copyWith({int? color, double? width, DrawTool? tool}) => InkTool(
    color: color ?? this.color,
    width: width ?? this.width,
    tool: tool ?? this.tool,
  );
}

final inkToolProvider = NotifierProvider<InkToolNotifier, InkTool>(
  InkToolNotifier.new,
);

class InkToolNotifier extends Notifier<InkTool> {
  @override
  InkTool build() => const InkTool();
  void setColor(int c) => state = state.copyWith(color: c);
  void setWidth(double w) => state = state.copyWith(width: w);
  void setTool(DrawTool t) => state = state.copyWith(tool: t);
}

final allBlocksProvider = StreamProvider<List<Block>>(
  (ref) => ref.watch(blockRepositoryProvider).watchAllBlocks(),
);

final mediaStoreProvider = Provider<MediaStore>((ref) => MediaStore());

/// Načtený obrázek podle odkazu `media` v bloku.
final mediaBytesProvider = FutureProvider.family<Uint8List?, String>(
  (ref, media) => ref.watch(mediaStoreProvider).load(media),
);
