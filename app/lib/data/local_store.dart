import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'repositories.dart';
import 'store_backend.dart';

/// Úložiště v zařízení pro prototyp, dokud není připojený Firebase.
///
/// Drží všechna data v paměti a s krátkým zpožděním je ukládá jako JSON
/// (soubory v zařízení, na webu úložiště prohlížeče). Implementuje stejná
/// rozhraní, jaká později splní Firestore.
class LocalStore implements NotebookRepository, BlockRepository {
  LocalStore._(this._backend);

  final StoreBackend? _backend;
  final _uuid = const Uuid();
  final Map<String, Notebook> _notebooks = {};
  final Map<String, Block> _blocks = {};
  final _changes = StreamController<void>.broadcast();
  Timer? _saveTimer;

  static Future<LocalStore> open({StoreBackend? backend}) async {
    final store = LocalStore._(backend ?? StoreBackend());
    await store._load();
    return store;
  }

  /// Úložiště jen v paměti, pro testy.
  static LocalStore inMemory() => LocalStore._(null);

  /// Bloky, které se nepodařilo načíst. Zůstávají v uloženém JSON beze
  /// změny, aby se nic neztratilo.
  final List<Object?> _unreadable = [];
  int get unreadableCount => _unreadable.length;

  Future<void> _load() async {
    final stored = await _backend!.read();
    if (stored == null) {
      await _seed();
      return;
    }
    for (final j in jsonDecode(stored.notebooks) as List) {
      try {
        final nb = Notebook.fromJson((j as Map).cast<String, Object?>());
        _notebooks[nb.id] = nb;
      } catch (_) {
        _unreadableNotebooks.add(j);
      }
    }
    final b = stored.blocks;
    if (b != null && b.isNotEmpty) {
      for (final j in jsonDecode(b) as List) {
        try {
          final bl = Block.fromJson((j as Map).cast<String, Object?>());
          _blocks[bl.id] = bl;
        } catch (_) {
          _unreadable.add(j);
        }
      }
    }
    debugPrint(
      'Data: ${_notebooks.length} sešitů, '
      '${_blocks.values.where((b) => !b.deleted).length} bloků',
    );
  }

  final List<Object?> _unreadableNotebooks = [];

  Future<void> _seed() async {
    final nb = await createNotebook(
      title: 'Vítejte v Sešitu',
      color: 0xFF1E88E5,
    );
    await createBlock(
      notebookId: nb.id,
      type: BlockType.text,
      data: const {
        'x': 24.0,
        'y': 30.0,
        'w': 742.0,
        'text':
            'Tohle je první sešit: jedna dlouhá stránka. Perem pište '
            'a kreslete kamkoli, přepis rukopisu se objeví v okraji vpravo. '
            'Tlačítkem Psát nebo nástrojem T přidáte strojový text '
            '(i diktováním), zvýrazňovačem a perem jde psát i přes něj.',
      },
    );
  }

  void _changed() {
    _changes.add(null);
    if (_backend == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _save() async {
    final backend = _backend;
    if (backend == null) return;
    await backend.write(
      StoredData(
        jsonEncode([
          for (final n in _notebooks.values) n.toJson(),
          ..._unreadableNotebooks,
        ]),
        jsonEncode([
          for (final b in _blocks.values) b.toJson(),
          ..._unreadable,
        ]),
      ),
    );
  }

  /// Okamžitě uloží čekající změny (při odchodu z aplikace).
  Future<void> flush() async {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      await _save();
    }
  }

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  // ---------------------------------------------------------------- sešity

  List<Notebook> _sortedNotebooks() =>
      _notebooks.values.where((n) => !n.deleted).toList()
        ..sort((a, b) => a.order.compareTo(b.order));

  @override
  Stream<List<Notebook>> watchNotebooks() => _watch(_sortedNotebooks);

  @override
  Future<Notebook> createNotebook({
    required String title,
    required int color,
    Paper paper = Paper.grid,
    int? background,
  }) async {
    final list = _sortedNotebooks();
    final now = DateTime.now();
    final nb = Notebook(
      id: _uuid.v4(),
      title: title,
      color: color,
      paper: paper,
      background: background,
      order: keyBetween(list.isEmpty ? null : list.last.order, null),
      createdAt: now,
      updatedAt: now,
    );
    _notebooks[nb.id] = nb;
    _changed();
    return nb;
  }

  @override
  Future<void> updateNotebook(Notebook notebook) async {
    _notebooks[notebook.id] = notebook.copyWith(updatedAt: DateTime.now());
    _changed();
  }

  @override
  Future<void> deleteNotebook(String id) async {
    final nb = _notebooks[id];
    if (nb == null) return;
    _notebooks[id] = nb.copyWith(deleted: true, updatedAt: DateTime.now());
    _changed();
  }

  // ---------------------------------------------------------------- bloky

  List<Block> _sortedBlocks(String notebookId) =>
      _blocks.values
          .where((b) => b.notebookId == notebookId && !b.deleted)
          .toList()
        ..sort((a, b) => a.order.compareTo(b.order));

  @override
  Stream<List<Block>> watchBlocks(String notebookId) =>
      _watch(() => _sortedBlocks(notebookId));

  @override
  Stream<List<Block>> watchAllBlocks() => _watch(() {
    final live = {
      for (final n in _notebooks.values)
        if (!n.deleted) n.id,
    };
    return _blocks.values
        .where((b) => !b.deleted && live.contains(b.notebookId))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  });

  @override
  Future<Block> createBlock({
    required String notebookId,
    required BlockType type,
    Map<String, Object?> data = const {},
    String? after,
    String? before,
  }) async {
    if (after == null && before == null) {
      final list = _sortedBlocks(notebookId);
      after = list.isEmpty ? null : list.last.order;
    }
    final now = DateTime.now();
    final block = Block(
      id: _uuid.v4(),
      notebookId: notebookId,
      type: type,
      order: keyBetween(after, before),
      createdAt: now,
      updatedAt: now,
      data: data,
      searchText: _searchTextFor(type, data),
    );
    _blocks[block.id] = block;
    _touchNotebook(notebookId, now);
    _changed();
    return block;
  }

  @override
  Future<void> updateBlockData(String id, Map<String, Object?> data) async {
    final b = _blocks[id];
    if (b == null) return;
    final now = DateTime.now();
    _blocks[id] = b.copyWith(
      data: data,
      searchText: _searchTextFor(b.type, data),
      updatedAt: now,
    );
    _touchNotebook(b.notebookId, now);
    _changed();
  }

  @override
  Future<void> moveBlock(String id, {String? after, String? before}) async {
    final b = _blocks[id];
    if (b == null) return;
    _blocks[id] = b.copyWith(
      order: keyBetween(after, before),
      updatedAt: DateTime.now(),
    );
    _changed();
  }

  @override
  Future<void> deleteBlock(String id) async {
    final b = _blocks[id];
    if (b == null) return;
    _blocks[id] = b.copyWith(deleted: true, updatedAt: DateTime.now());
    _changed();
  }

  @override
  Future<void> restoreBlock(String id) async {
    final b = _blocks[id];
    if (b == null || !b.deleted) return;
    _blocks[id] = b.copyWith(deleted: false, updatedAt: DateTime.now());
    _changed();
  }

  void _touchNotebook(String id, DateTime now) {
    final nb = _notebooks[id];
    if (nb != null) _notebooks[id] = nb.copyWith(updatedAt: now);
  }

  static String _searchTextFor(BlockType type, Map<String, Object?> data) =>
      switch (type) {
        BlockType.text => normalizeForSearch((data['text'] as String?) ?? ''),
        BlockType.table => normalizeForSearch(
          ((data['cells'] as Map?) ?? const {}).values.join(' '),
        ),
        BlockType.drawing => normalizeForSearch(
          (data['recognizedText'] as String?) ?? '',
        ),
        _ => '',
      };
}
