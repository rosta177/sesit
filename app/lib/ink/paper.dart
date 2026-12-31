import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

/// Pozadí sešitu: čistý, čtverečkovaný nebo linkovaný papír.
/// Kreslí se jen jako pozadí, nikdy se neukládá do kresby.
class PaperPainter extends CustomPainter {
  const PaperPainter({required this.paper, this.offsetY = 0});

  final Paper paper;

  /// Posun mřížky, aby navazovala mezi bloky (prototyp ho zatím nevyužívá).
  final double offsetY;

  static const double gridStep = 20;
  static const double lineStep = 32;

  @override
  void paint(Canvas canvas, Size size) {
    switch (paper) {
      case Paper.plain:
        return;
      case Paper.grid:
        final p = Paint()
          ..color = const Color(0x2A3F6FB5)
          ..strokeWidth = 1;
        for (var x = 0.0; x <= size.width; x += gridStep) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
        for (var y = -offsetY % gridStep; y <= size.height; y += gridStep) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
      case Paper.lined:
        final p = Paint()
          ..color = const Color(0x333F6FB5)
          ..strokeWidth = 1;
        for (
          var y = lineStep - offsetY % lineStep;
          y <= size.height;
          y += lineStep
        ) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
    }
  }

  @override
  bool shouldRepaint(PaperPainter old) =>
      old.paper != paper || old.offsetY != offsetY;
}
