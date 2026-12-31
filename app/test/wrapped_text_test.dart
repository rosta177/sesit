import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zapisnik/blocks/wrapped_text.dart';

void main() {
  test('text obteče obrázek vlevo a pod ním pokračuje od kraje', () {
    final lines = layoutWrapped(
      text: List.filled(60, 'slovo').join(' '),
      style: const TextStyle(fontSize: 20),
      width: 500,
      lineHeight: 30,
      obstacles: const [Rect.fromLTWH(0, 0, 200, 120)],
    );
    for (final l in lines) {
      if (l.offset.dy < 120) {
        expect(l.offset.dx, greaterThanOrEqualTo(212));
      }
    }
    expect(lines.last.offset.dx, 0);
  });
}
