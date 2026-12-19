import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  test('sešit přežije serializaci', () {
    final n = Notebook(
      id: 'n1',
      title: 'Dílna',
      color: 0xFFE53935,
      background: 0xFFFFF8E1,
      paper: Paper.lined,
      order: 'a0',
      createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(2000),
    );
    final back = Notebook.fromJson(n.toJson());
    expect(back.title, 'Dílna');
    expect(back.paper, Paper.lined);
    expect(back.background, 0xFFFFF8E1);
    expect(back.updatedAt, n.updatedAt);
  });

  test('blok přežije serializaci a neznámý typ nespadne', () {
    final b = Block(
      id: 'b1',
      notebookId: 'n1',
      type: BlockType.text,
      order: 'a0',
      createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(1000),
      data: const {'text': 'Ahoj'},
    );
    expect(Block.fromJson(b.toJson()).text, 'Ahoj');
    final j = b.toJson()..['type'] = 'budouciTyp';
    expect(Block.fromJson(j).type, BlockType.text);
  });

  test('normalizace pro hledání', () {
    expect(
      normalizeForSearch('  Příliš   ŽLUŤOUČKÝ kůň '),
      'prilis zlutoucky kun',
    );
  });

  test('tah pera přežije serializaci', () {
    final s = InkStroke(
      color: 0xFF000000,
      width: 3,
      input: InkInput.stylus,
      points: const [InkPoint(1, 2, 0.5, 0), InkPoint(3, 4, 0.7, 8)],
    );
    final back = InkStroke.fromJson(s.toJson());
    expect(back.points, hasLength(2));
    expect(back.points.last.pressure, 0.7);
    expect(back.input, InkInput.stylus);
  });

  test('predikce pokračuje ve směru pohybu', () {
    final pts = [
      for (var i = 0; i < 10; i++) InkPoint(i * 2.0, 0, 0.5, i * 4.0),
    ];
    final pred = predictPoints(pts, aheadMs: 16, count: 2);
    expect(pred, hasLength(2));
    expect(pred.last.x, closeTo(18 + 8, 0.01));
    expect(pred.last.y, 0);
  });

  test('predikce se omezí na maximální vzdálenost', () {
    final pts = [
      for (var i = 0; i < 5; i++) InkPoint(i * 100.0, 0, 0.5, i * 4.0),
    ];
    final pred = predictPoints(pts, maxDistance: 30);
    expect(pred.last.x - pts.last.x, closeTo(30, 0.01));
  });
}
