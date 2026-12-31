import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Tažení, které vyhraje hned při dotyku. Úchyty (přesun bloku, kopírování
/// buňky) leží na rolovací stránce; běžné tažení by prohrálo s rolováním.
class EagerPan extends StatelessWidget {
  const EagerPan({
    super.key,
    required this.child,
    this.onStart,
    required this.onUpdate,
    required this.onEnd,
  });

  final Widget child;
  final GestureDragStartCallback? onStart;
  final GestureDragUpdateCallback onUpdate;
  final GestureDragEndCallback onEnd;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      _EagerPanRecognizer:
          GestureRecognizerFactoryWithHandlers<_EagerPanRecognizer>(
            _EagerPanRecognizer.new,
            (r) => r
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = onStart
              ..onUpdate = onUpdate
              ..onEnd = onEnd,
          ),
    },
    child: child,
  );
}

class _EagerPanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
