import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  test('přichycení úhlu na 15°', () {
    final p = snapAngle(0, 0, 100, 3); // skoro vodorovně
    expect(p.x, closeTo(100.045, 0.01));
    expect(p.y, closeTo(0, 1e-9));
    final q = snapAngle(0, 0, 50, 52); // skoro 45°
    expect(q.x, closeTo(q.y, 1e-9));
  });

  test('přichycení na mřížku', () {
    expect(snapToGrid(29, 20), 20);
    expect(snapToGrid(31, 20), 40);
  });

  test('vzdálenost od obrysu tvarů', () {
    final r = InkShape(
      kind: ShapeKind.rect,
      x1: 0,
      y1: 0,
      x2: 100,
      y2: 50,
      color: 0,
      width: 2,
    );
    expect(r.distanceTo(50, 2), closeTo(2, 1e-9));
    expect(r.distanceTo(50, 25), closeTo(25, 1e-9));
    final c = InkShape(
      kind: ShapeKind.circle,
      x1: 0,
      y1: 0,
      x2: 10,
      y2: 0,
      color: 0,
      width: 2,
    );
    expect(c.distanceTo(0, 12), closeTo(2, 1e-9));
  });

  test('tvar přežije serializaci', () {
    final s = InkShape(
      kind: ShapeKind.arrow,
      x1: 1,
      y1: 2,
      x2: 3,
      y2: 4,
      color: 5,
      width: 2,
    );
    final b = InkShape.fromJson(s.toJson());
    expect(b.kind, ShapeKind.arrow);
    expect([b.x1, b.y1, b.x2, b.y2], [1, 2, 3, 4]);
  });

  test('posun a zvětšení tahů i tvarů', () {
    final shape = InkShape(
      kind: ShapeKind.line,
      x1: 10,
      y1: 10,
      x2: 20,
      y2: 10,
      color: 0,
      width: 2,
    );
    final stroke = InkStroke(
      color: 0,
      width: 2,
      input: InkInput.stylus,
      points: [const InkPoint(10, 20, 0.5, 0)],
    );
    transformInk([shape, stroke], cx: 10, cy: 10, scale: 2, dx: 5);
    expect([shape.x1, shape.x2, shape.y2], [15, 35, 10]);
    expect([stroke.points.single.x, stroke.points.single.y], [15, 30]);
  });
}
