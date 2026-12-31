import 'dart:ui';

import 'package:core/core.dart';

import '../blocks/table_block.dart';
import 'page_layout.dart';

/// Obrázky a tabulky na stránce, které strojový text obtéká.
/// [scaleOf] vrátí dočasné zvětšení obrázku během gesta.
List<Rect> obstacleRects(
  List<Block> blocks, {
  double Function(Block b)? scaleOf,
}) => [
  for (final b in blocks)
    if (b.type == BlockType.photo && isPlaced(b))
      Rect.fromLTWH(
        (b.data['x'] as num).toDouble(),
        (b.data['y'] as num).toDouble(),
        ((b.data['w'] as num?)?.toDouble() ?? 400) * (scaleOf?.call(b) ?? 1),
        ((b.data['h'] as num?)?.toDouble() ?? 300) * (scaleOf?.call(b) ?? 1),
      )
    else if (b.type == BlockType.table && isPlaced(b))
      Offset((b.data['x'] as num).toDouble(), (b.data['y'] as num).toDouble()) &
          TableBlockView.sizeOf(b) * PageLayout.tableScale,
];

/// Překážky v souřadnicích textového bloku na [x], [y] šířky [w].
List<Rect> obstaclesFor(List<Rect> all, double x, double y, double w) => [
  for (final o in all)
    if (o.right > x && o.left < x + w && o.bottom > y) o.shift(Offset(-x, -y)),
];

/// Části tabulky s tlačítky (záhlaví a lišta pod ní) na stránce.
List<Rect> tableControlRects(Block b) {
  const k = PageLayout.tableScale;
  final x = (b.data['x'] as num).toDouble();
  final y = (b.data['y'] as num).toDouble();
  final size = TableBlockView.sizeOf(b) * k;
  final gridBottom = y + size.height - 40 * k;
  final out = [
    // Rozbalovací tlačítko „Možnosti“ pod mřížkou.
    Rect.fromLTWH(x, gridBottom, 150 * k, 40 * k),
  ];
  if (TableBlockView.headersOf(b)) {
    const hs = TableBlockView.headerSize * k;
    out
      ..add(Rect.fromLTWH(x, y, size.width, hs * 0.75))
      ..add(Rect.fromLTWH(x, y, hs, size.height - 40 * k));
  }
  // Úchyt pro kopírování v upravované buňce bere i pero.
  final a = TableBlockView.activeCell.value;
  if (a != null && a.$1 == b.id) {
    final r = TableBlockView.fillHandleRect(b, a.$2, a.$3);
    out.add(
      Rect.fromLTRB(
        x + r.left * k - 8,
        y + r.top * k - 8,
        x + r.right * k + 8,
        y + r.bottom * k + 8,
      ),
    );
  }
  return out;
}
