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
