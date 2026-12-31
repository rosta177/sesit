import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/ink/ink_canvas.dart';
import 'package:zapisnik/ink/ink_controller.dart';

Future<InkController> _pump(WidgetTester tester) async {
  final ink = InkController();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: InkCanvas(controller: ink, paper: Paper.grid),
      ),
    ),
  );
  return ink;
}

Future<void> _drag(WidgetTester t, Offset a, Offset b) async {
  final g = await t.createGesture(kind: PointerDeviceKind.stylus);
  await g.down(a);
  for (var i = 1; i <= 5; i++) {
    await g.moveTo(Offset.lerp(a, b, i / 5)!);
  }
  await g.up();
  await t.pump();
}

void main() {
  testWidgets('čára se přichytí na mřížku a úhel', (tester) async {
    final ink = await _pump(tester);
    ink
      ..tool = DrawTool.line
      ..gridStep = 20;
    await _drag(tester, const Offset(102, 98), const Offset(301, 104));
    expect(ink.shapes, hasLength(1));
    final s = ink.shapes.single;
    expect(s.x1, 100);
    expect(s.y1, 100);
    expect(s.y2, closeTo(100, 1e-6), reason: 'vodorovně');
  });

  testWidgets('zpět odebírá tahy i tvary v pořadí kreslení', (tester) async {
    final ink = await _pump(tester);
    await _drag(tester, const Offset(50, 50), const Offset(90, 80));
    ink.tool = DrawTool.rect;
    await _drag(tester, const Offset(100, 100), const Offset(200, 160));
    expect(ink.strokes, hasLength(1));
    expect(ink.shapes, hasLength(1));
    ink.undo();
    expect(ink.shapes, isEmpty);
    expect(ink.strokes, hasLength(1));
    ink.undo();
    expect(ink.strokes, isEmpty);
  });

  testWidgets('guma maže tvar', (tester) async {
    final ink = await _pump(tester);
    ink.tool = DrawTool.circle;
    await _drag(tester, const Offset(200, 200), const Offset(250, 200));
    expect(ink.shapes, hasLength(1));
    ink.tool = DrawTool.eraser;
    await _drag(tester, const Offset(250, 195), const Offset(252, 205));
    expect(ink.shapes, isEmpty);
  });

  testWidgets('laso zakroužkuje tahy, posune je a smaže', (tester) async {
    final ink = await _pump(tester);
    await _drag(tester, const Offset(100, 100), const Offset(150, 120));
    await _drag(tester, const Offset(400, 400), const Offset(450, 420));
    ink.tool = DrawTool.select;
    final g = await tester.createGesture(kind: PointerDeviceKind.stylus);
    await g.down(const Offset(80, 80));
    for (final p in const [
      Offset(200, 80),
      Offset(200, 200),
      Offset(80, 200),
      Offset(80, 85),
    ]) {
      await g.moveTo(p);
    }
    await g.up();
    await tester.pump();
    expect(ink.selected, hasLength(1));
    final before = ink.selectionBounds!;
    await _drag(tester, const Offset(105, 105), const Offset(205, 155));
    final after = ink.selectionBounds!;
    expect(after.left - before.left, closeTo(100, 0.5));
    expect(after.top - before.top, closeTo(50, 0.5));
    ink.scaleSelection(2, after.topLeft);
    expect(ink.selectionBounds!.width, closeTo(after.width * 2, 0.5));
    ink.deleteSelection();
    expect(ink.strokes, hasLength(1));
  });

  test('pero na tlačítku tabulky nekreslí', () {
    final c = InkController()..blockedAt = (p) => p.dy > 100 && p.dy < 150;
    expect(
      c.accepts(
        const PointerDownEvent(
          kind: PointerDeviceKind.stylus,
          position: Offset(10, 120),
        ),
      ),
      isFalse,
    );
    expect(
      c.accepts(
        const PointerDownEvent(
          kind: PointerDeviceKind.stylus,
          position: Offset(10, 300),
        ),
      ),
      isTrue,
    );
  });
}
