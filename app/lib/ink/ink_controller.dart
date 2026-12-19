import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// Stav kreslicí plochy: hotové tahy, rozpracovaný tah a predikce.
///
/// Hotové tahy a živý tah mají samostatné notifikace, aby se při kreslení
/// překreslovala jen vrstva s aktuálním tahem (architektura kap. 7.2).
class InkController {
  InkController({List<InkStroke>? strokes}) : strokes = strokes ?? [];

  final List<InkStroke> strokes;

  /// Mění se po dokončení tahu, smazání nebo vymazání plochy.
  final committed = Signal();

  /// Mění se s každým bodem rozpracovaného tahu.
  final live = Signal();

  InkStroke? current;
  List<InkPoint> predicted = const [];

  int color = 0xFF1A1A1A;
  double width = 2.5;
  bool prediction = true;

  /// Smí prst kreslit? Po prvním dotyku perem se vypne (odmítnutí dlaně).
  bool fingerDraws = true;
  bool stylusSeen = false;

  int? _activePointer;
  Duration? _strokeStart;
  ui.Picture? _cache;

  /// Volá se po dokončení tahu nebo smazání, pro ukládání.
  VoidCallback? onChanged;

  bool get isEmpty => strokes.isEmpty && current == null;

  static InkInput inputOf(PointerDeviceKind kind) => switch (kind) {
    PointerDeviceKind.stylus => InkInput.stylus,
    PointerDeviceKind.touch => InkInput.touch,
    PointerDeviceKind.mouse => InkInput.mouse,
    _ => InkInput.unknown,
  };

  /// Má tato událost kreslit? Pero a myš vždy, prst jen když je povolený.
  bool accepts(PointerEvent e) {
    switch (e.kind) {
      case PointerDeviceKind.stylus:
      case PointerDeviceKind.invertedStylus:
      case PointerDeviceKind.mouse:
        return true;
      case PointerDeviceKind.touch:
        return fingerDraws;
      default:
        return false;
    }
  }

  static double pressureOf(PointerEvent e) {
    if (e.kind != PointerDeviceKind.stylus &&
        e.kind != PointerDeviceKind.invertedStylus) {
      return 0.5;
    }
    final range = e.pressureMax - e.pressureMin;
    if (range <= 0) return 0.5;
    return ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0);
  }

  void pointerDown(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus) {
      if (!stylusSeen) {
        stylusSeen = true;
        fingerDraws = false;
      }
    }
    if (_activePointer != null || !accepts(e)) return;
    if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryButton) {
      return;
    }
    _activePointer = e.pointer;
    if (e.kind == PointerDeviceKind.invertedStylus) {
      _erase(e.localPosition);
      return;
    }
    _strokeStart = e.timeStamp;
    current = InkStroke(color: color, width: width, input: inputOf(e.kind))
      ..points.add(_point(e));
    predicted = const [];
    live.notify();
  }

  void pointerMove(PointerMoveEvent e) {
    if (e.pointer != _activePointer) return;
    if (e.kind == PointerDeviceKind.invertedStylus) {
      _erase(e.localPosition);
      return;
    }
    final s = current;
    if (s == null) return;
    s.points.add(_point(e));
    predicted = prediction ? predictPoints(s.points) : const [];
    live.notify();
  }

  void pointerUp(PointerEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    final s = current;
    current = null;
    predicted = const [];
    if (s != null && s.points.isNotEmpty) {
      strokes.add(s);
      _invalidate();
      onChanged?.call();
    }
    live.notify();
  }

  void pointerCancel(PointerCancelEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    current = null;
    predicted = const [];
    live.notify();
  }

  InkPoint _point(PointerEvent e) => InkPoint(
    e.localPosition.dx,
    e.localPosition.dy,
    pressureOf(e),
    (e.timeStamp - (_strokeStart ?? e.timeStamp)).inMicroseconds / 1000,
  );

  void _erase(ui.Offset p) {
    const r2 = 12.0 * 12.0;
    final before = strokes.length;
    strokes.removeWhere(
      (s) => s.points.any((q) {
        final dx = q.x - p.dx, dy = q.y - p.dy;
        return dx * dx + dy * dy < r2;
      }),
    );
    if (strokes.length != before) {
      _invalidate();
      onChanged?.call();
    }
  }

  void clear() {
    strokes.clear();
    current = null;
    _invalidate();
    onChanged?.call();
    live.notify();
  }

  void undo() {
    if (strokes.isEmpty) return;
    strokes.removeLast();
    _invalidate();
    onChanged?.call();
  }

  /// Přidá hotové tahy najednou (zátěžový test).
  void addAll(Iterable<InkStroke> more) {
    strokes.addAll(more);
    _invalidate();
    onChanged?.call();
  }

  void _invalidate() {
    _cache?.dispose();
    _cache = null;
    committed.notify();
  }

  /// Hotové tahy nahrané jednou do [ui.Picture], překresluje se jen při změně.
  ui.Picture committedPicture() {
    final cached = _cache;
    if (cached != null) return cached;
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    for (final s in strokes) {
      paintStroke(canvas, s, const []);
    }
    return _cache = rec.endRecording();
  }

  void dispose() {
    _cache?.dispose();
    committed.dispose();
    live.dispose();
  }
}

/// Jednoduchá notifikace bez hodnoty.
class Signal extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Vykreslí tah. Při proměnném tlaku kreslí úsečky s tloušťkou podle tlaku,
/// při konstantní tloušťce jednu vyhlazenou cestu.
void paintStroke(ui.Canvas canvas, InkStroke s, List<InkPoint> predicted) {
  final pts = predicted.isEmpty ? s.points : [...s.points, ...predicted];
  if (pts.isEmpty) return;
  final paint = ui.Paint()
    ..color = ui.Color(s.color)
    ..strokeCap = ui.StrokeCap.round
    ..strokeJoin = ui.StrokeJoin.round
    ..style = ui.PaintingStyle.stroke
    ..isAntiAlias = true;

  if (pts.length == 1) {
    final p = pts.first;
    canvas.drawCircle(
      ui.Offset(p.x, p.y),
      s.widthAt(p.pressure) / 2,
      paint..style = ui.PaintingStyle.fill,
    );
    return;
  }

  if (s.input != InkInput.stylus) {
    paint.strokeWidth = s.width;
    final path = ui.Path()..moveTo(pts.first.x, pts.first.y);
    for (var i = 1; i < pts.length - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      path.quadraticBezierTo(a.x, a.y, (a.x + b.x) / 2, (a.y + b.y) / 2);
    }
    path.lineTo(pts.last.x, pts.last.y);
    canvas.drawPath(path, paint);
    return;
  }

  for (var i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    paint.strokeWidth = s.widthAt((a.pressure + b.pressure) / 2);
    canvas.drawLine(ui.Offset(a.x, a.y), ui.Offset(b.x, b.y), paint);
  }
}
