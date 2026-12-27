import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Zvětší dítě [scale]krát včetně velikosti v rozvržení a zásahů dotykem.
///
/// `Transform.scale` mění jen vykreslení: zvětšená část leží mimo
/// rozvržení, a proto na ni nejde klepnout (tlačítka pod tabulkou).
class ScaledBox extends SingleChildRenderObjectWidget {
  const ScaledBox({super.key, required this.scale, super.child});

  final double scale;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderScaledBox(scale);

  @override
  void updateRenderObject(BuildContext context, RenderScaledBox renderObject) {
    renderObject.scale = scale;
  }
}

class RenderScaledBox extends RenderProxyBox {
  RenderScaledBox(this._scale);

  double _scale;
  set scale(double v) {
    if (v == _scale) return;
    _scale = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = constraints;
    child!.layout(
      BoxConstraints(
        maxWidth: c.maxWidth.isFinite ? c.maxWidth / _scale : double.infinity,
        maxHeight: c.maxHeight.isFinite
            ? c.maxHeight / _scale
            : double.infinity,
      ),
      parentUsesSize: true,
    );
    size = c.constrain(child!.size * _scale);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.diagonal3Values(_scale, _scale, 1),
      super.paint,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: Matrix4.diagonal3Values(_scale, _scale, 1),
      position: position,
      hitTest: (result, position) => child!.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(Matrix4.diagonal3Values(_scale, _scale, 1));
  }
}
