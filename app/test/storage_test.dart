import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapisnik/data/datastore_reader.dart';
import 'package:zapisnik/data/local_store.dart';
import 'package:zapisnik/data/store_backend.dart';

List<int> _varint(int v) {
  final out = <int>[];
  while (v >= 0x80) {
    out.add((v & 0x7f) | 0x80);
    v >>= 7;
  }
  out.add(v);
  return out;
}

List<int> _field(int n, List<int> bytes) => [
  ..._varint(n << 3 | 2),
  ..._varint(bytes.length),
  ...bytes,
];

List<int> _entry(String key, List<int> value) =>
    _field(1, [..._field(1, utf8.encode(key)), ..._field(2, value)]);

class _MemoryBackend implements StoreBackend {
  _MemoryBackend(this.data);

  StoredData? data;

  @override
  Future<StoredData?> read() async => data;

  @override
  Future<void> write(StoredData d) async => data = d;

  @override
  Future<void> appendErrorLog(String text) async {}

  @override
  Future<String?> takeErrorLog() async => null;

  @override
  Future<String> describe() async => '';
}

void main() {
  test('čte texty ze souboru DataStore a přeskočí jiné typy', () {
    final long = 'á' * 100000;
    final bytes = Uint8List.fromList([
      ..._entry('flag', [0x08, 0x01]), // bool
      ..._entry(notebooksKey, _field(5, utf8.encode('[1]'))),
      ..._entry(blocksKey, _field(5, utf8.encode(long))),
    ]);
    final map = readDataStoreStrings(bytes);
    expect(map[notebooksKey], '[1]');
    expect(map[blocksKey], long);
    expect(map.containsKey('flag'), isFalse);
  });

  test('nečitelný blok se nezahodí a aplikace se otevře', () async {
    final nb = Notebook(
      id: 'n1',
      title: 'Sešit',
      color: 0xFF000000,
      paper: Paper.plain,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final backend = _MemoryBackend(
      StoredData(
        jsonEncode([nb.toJson()]),
        jsonEncode([
          {'rozbity': true},
        ]),
      ),
    );
    final store = await LocalStore.open(backend: backend);
    expect(store.unreadableCount, 1);
    await store.createBlock(
      notebookId: 'n1',
      type: BlockType.text,
      data: const {'text': 'ahoj'},
    );
    await store.flush();
    final saved = jsonDecode(backend.data!.blocks!) as List;
    expect(saved, hasLength(2));
    expect(saved.last, equals({'rozbity': true}));
  });

  test('velká tabulka se uloží a po novém otevření je celá', () async {
    final backend = _MemoryBackend(null);
    final store = await LocalStore.open(backend: backend);
    final nb = (await store.watchNotebooks().first).first;
    final cells = <String, String>{
      for (var r = 0; r < 200; r++)
        for (var c = 0; c < 5; c++) cellAddress(c, r): 'r$r c$c, text',
    };
    final b = await store.createBlock(
      notebookId: nb.id,
      type: BlockType.table,
      data: {'x': 24.0, 'y': 400.0, 'rows': 200, 'cols': 5, 'cells': cells},
    );
    await store.flush();
    final again = await LocalStore.open(backend: backend);
    final blocks = await again.watchBlocks(nb.id).first;
    final t = blocks.firstWhere((x) => x.id == b.id);
    expect((t.data['cells'] as Map).length, 1000);
    expect(blocks.length, 2, reason: 'uvítací text zůstal');
  });
}
