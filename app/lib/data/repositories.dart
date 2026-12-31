import 'package:core/core.dart';

/// Rozhraní úložiště sešitů. UI mluví jen s ním, takže jde později vyměnit
/// místní úložiště za Firestore bez přepisování obrazovek (architektura kap. 4).
abstract interface class NotebookRepository {
  /// Nesmazané sešity seřazené podle [Notebook.order].
  Stream<List<Notebook>> watchNotebooks();

  Future<Notebook> createNotebook({
    required String title,
    required int color,
    Paper paper = Paper.grid,
    int? background,
  });

  Future<void> updateNotebook(Notebook notebook);

  /// Měkké smazání (`deleted: true`), aby se smazání propsalo na ostatní zařízení.
  Future<void> deleteNotebook(String id);
}

/// Rozhraní úložiště bloků.
abstract interface class BlockRepository {
  /// Nesmazané bloky jednoho sešitu seřazené podle [Block.order].
  Stream<List<Block>> watchBlocks(String notebookId);

  /// Nesmazané bloky ze všech sešitů, od nejnovějších podle [Block.createdAt].
  /// Podklad pro chronologický přehled a hledání.
  Stream<List<Block>> watchAllBlocks();

  /// Vytvoří blok mezi bloky s pořadím [after] a [before]
  /// (`null` = začátek nebo konec sešitu).
  Future<Block> createBlock({
    required String notebookId,
    required BlockType type,
    Map<String, Object?> data = const {},
    String? after,
    String? before,
  });

  Future<void> updateBlockData(String id, Map<String, Object?> data);

  /// Přesune blok mezi bloky s pořadím [after] a [before].
  Future<void> moveBlock(String id, {String? after, String? before});

  Future<void> deleteBlock(String id);

  /// Vrátí smazaný blok zpět (Zpět po smazání).
  Future<void> restoreBlock(String id);
}
