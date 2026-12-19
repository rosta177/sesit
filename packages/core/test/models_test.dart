import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  lineGroupingTests();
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

InkStroke _line(double x, double y, double w, double h) => InkStroke(
  color: 0,
  width: 2,
  input: InkInput.stylus,
  points: [InkPoint(x, y, 0.5, 0), InkPoint(x + w, y + h, 0.5, 10)],
);

void lineGroupingTests() {
  test('tahy se rozdělí do řádků shora dolů a zleva doprava', () {
    final a = _line(100, 10, 20, 40); // řádek 1, vpravo
    final b = _line(10, 12, 20, 38); // řádek 1, vlevo
    final dot = _line(50, 0, 2, 2); // háček nad řádkem 1
    final c = _line(10, 100, 30, 40); // řádek 2
    final lines = groupStrokesIntoLines([c, a, dot, b]);
    expect(lines, hasLength(2));
    expect(lines[0], [b, dot, a]);
    expect(lines[1], [c]);
  });
}
