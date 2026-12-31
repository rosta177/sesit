import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapisnik/export/export_data.dart';
import 'package:zapisnik/export/export_docx.dart';
import 'package:zapisnik/export/export_pdf.dart';
import 'package:zapisnik/page/ink_clusters.dart';

// 1×1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

Block _block(String id, BlockType type, Map<String, Object?> data) => Block(
  id: id,
  notebookId: 'n',
  type: type,
  order: 'a0',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  data: data,
);

ExportData _data() {
  final stroke = InkStroke(
    color: 0xFF000000,
    width: 3,
    input: InkInput.stylus,
    points: [
      for (var i = 0; i < 20; i++)
        InkPoint(100.0 + i * 5, 900.0 + (i % 5) * 4, 0.5, i * 10.0),
    ],
  );
  return ExportData(
    notebook: Notebook(
      id: 'n',
      title: 'Zkušební sešit',
      color: 0xFF1E88E5,
      order: 'a0',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      background: 0xFFE8F5E9,
    ),
    blocks: [
      _block('t', BlockType.text, {
        'x': 24.0,
        'y': 30.0,
        'w': 742.0,
        'text': 'Příliš žluťoučký kůň úpěl ďábelské ódy. ' * 8,
      }),
      _block('p', BlockType.photo, {
        'x': 24.0,
        'y': 60.0,
        'w': 200.0,
        'h': 150.0,
        'media': 'local:x',
      }),
      _block('tab', BlockType.table, {
        'x': 24.0,
        'y': 400.0,
        'rows': 3,
        'cols': 2,
        'cells': {'A1': '10', 'A2': '2,5', 'A3': '=SUMA(A1:A2)', 'B1': 'cena'},
        'fmt': {
          'A3': {'k': 'currency', 'b': true},
        },
      }),
    ],
    clusters: [
      InkCluster(strokes: [stroke], recognized: 'ahoj světe'),
    ],
    photos: {'p': Uint8List.fromList(_png)},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDF se vytvoří', () async {
    final bytes = await exportPdf(_data());
    expect(utf8.decode(bytes.sublist(0, 5)), '%PDF-');
    File('${Directory.systemTemp.path}/sesit-export.pdf')
        .writeAsBytesSync(bytes);
  });

  test('Word obsahuje text, tabulku, obrázky a přepis', () async {
    final bytes = await exportDocx(
      _data(),
      renderInk: (_) async => Uint8List.fromList(_png),
    );
    File('${Directory.systemTemp.path}/sesit-export.docx')
        .writeAsBytesSync(bytes);
    final zip = ZipDecoder().decodeBytes(bytes);
    final doc = utf8.decode(zip.findFile('word/document.xml')!.content);
    expect(doc, contains('žluťoučký'));
    expect(doc, contains('12,50 Kč'));
    expect(doc, contains('ahoj světe'));
    expect(zip.findFile('word/media/image1.png'), isNotNull);
    expect(zip.findFile('word/media/image2.png'), isNotNull);
  });
}
