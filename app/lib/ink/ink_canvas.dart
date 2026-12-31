import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'ink_controller.dart';
import 'paper.dart';

/// Kreslicí plocha: papír, vrstva hotových tahů a vrstva živého tahu.
///
/// Události bere přímo z [Listener], bez čekání na rozhodnutí gest,
/// aby se nepřidávalo zpoždění. Dotyky, které plocha kreslí, si hned
/// přivlastní ([EagerGestureRecognizer]), takže okolní seznam neroluje.
class InkCanvas extends StatelessWidget {
  const InkCanvas({
    super.key,
    required this.controller,
    this.paper = Paper.grid,
    this.onPointerEvent,
  });

  final InkController controller;
  final Paper paper;

  /// Každá surová událost ukazatele, pro měření v testu pera.
  final void Function(PointerEvent event)? onPointerEvent;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ClipRect(
      child: RawGestureDetector(
        gestures: {
          _InkClaimRecognizer:
              GestureRecognizerFactoryWithHandlers<_InkClaimRecognizer>(
                () => _InkClaimRecognizer(c),
                (r) => r.controller = c,
              ),
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            c.pointerDown(e);
            onPointerEvent?.call(e);
          },
          onPointerMove: (e) {
            c.pointerMove(e);
            onPointerEvent?.call(e);
          },
          onPointerUp: (e) {
            c.pointerUp(e);
            onPointerEvent?.call(e);
          },
          onPointerCancel: (e) {
            c.pointerCancel(e);
            onPointerEvent?.call(e);
          },
          onPointerHover: onPointerEvent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(painter: PaperPainter(paper: paper)),
              ),
              RepaintBoundary(
                child: CustomPaint(painter: _CommittedPainter(c)),
              ),
              CustomPaint(painter: _LivePainter(c)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hned vyhraje arénu gest pro dotyky, které plocha kreslí,
/// ostatní (prst při kreslení perem) nechá rolovat stránku.
class _InkClaimRecognizer extends EagerGestureRecognizer {
  _InkClaimRecognizer(this.controller);
  InkController controller;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      controller.accepts(event) && super.isPointerAllowed(event);
}

class _CommittedPainter extends CustomPainter {
  _CommittedPainter(this.c) : super(repaint: c.committed);
  final InkController c;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPicture(c.committedPicture());

  @override
  bool shouldRepaint(_CommittedPainter old) => old.c != c;
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.c) : super(repaint: c.live);
  final InkController c;

  @override
  void paint(Canvas canvas, Size size) {
    final s = c.current;
    if (s != null) paintStroke(canvas, s, c.predicted);
    final shape = c.currentShape;
    if (shape != null) paintShape(canvas, shape);
  }

  @override
  bool shouldRepaint(_LivePainter old) => old.c != c;
}
