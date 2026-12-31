import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import '../page/page_layout.dart' show inkBounds;

/// Stav kreslicí plochy: hotové tahy, rozpracovaný tah a predikce.
///
/// Hotové tahy a živý tah mají samostatné notifikace, aby se při kreslení
/// překreslovala jen vrstva s aktuálním tahem (architektura kap. 7.2).
/// Nástroj kreslicí plochy.
enum DrawTool {
  pen,
  highlighter,
  line,
  arrow,
  rect,
  circle,
  eraser,
  select,
  text,
}

class InkController {
  InkController({List<InkStroke>? strokes, List<InkShape>? shapes})
    : strokes = strokes ?? [],
      shapes = shapes ?? [] {
    _history.addAll(this.strokes);
    _history.addAll(this.shapes);
  }

  final List<InkStroke> strokes;
  final List<InkShape> shapes;

  /// Pořadí přidaných tahů a tvarů pro „zpět“.
  final List<Object> _history = [];

  DrawTool tool = DrawTool.pen;

  /// Krok mřížky pro přichytávání tvarů, `null` = bez mřížky.
  double? gridStep;

  /// Rozpracovaný tvar.
  InkShape? currentShape;

  /// Mění se po dokončení tahu, smazání nebo vymazání plochy.
  final committed = Signal();

  /// Mění se s každým bodem rozpracovaného tahu.
  final live = Signal();

  InkStroke? current;
  List<InkPoint> predicted = const [];

  int color = 0xFF1E5BD8;
  double width = 2.5;
  bool prediction = true;

  /// Smí prst kreslit? Po prvním dotyku perem se vypne (odmítnutí dlaně).
  bool fingerDraws = true;
  bool stylusSeen = false;
  PointerDeviceKind? _activeKind;

  int? _activePointer;
  Duration? _strokeStart;
  ui.Picture? _cache;

  /// Volá se po dokončení tahu nebo smazání, pro ukládání.
  VoidCallback? onChanged;

  /// Přidaný tah nebo tvar ([InkStroke] / [InkShape]).
  void Function(Object item)? onAdded;

  /// Odebrané tahy a tvary (guma, zpět, vymazání).
  void Function(List<Object> items)? onRemoved;

  /// Posunuté nebo zvětšené tahy a tvary (výběr).
  void Function(Set<Object> items)? onModified;

  /// Vybrané tahy a tvary (nástroj Výběr).
  final Set<Object> selected = {};

  /// Rozpracované laso: čára, kterou uživatel kresbu zakroužkuje.
  List<ui.Offset>? lassoDraft;
  ui.Offset? _dragLast;
  ui.Offset? _scaleAnchor;
  double _scaleLastDist = 0;

  /// Ohraničení výběru.
  ui.Rect? get selectionBounds => selected.isEmpty
      ? null
      : inkBounds(
          selected.whereType<InkStroke>().toList(),
          selected.whereType<InkShape>().toList(),
        );

  void clearSelection() {
    if (selected.isEmpty) return;
    selected.clear();
    live.notify();
  }

  /// Zvětší výběr kolem [center] (gesto dvěma prsty).
  void scaleSelection(double factor, ui.Offset center) {
    if (selected.isEmpty) return;
    transformInk(selected, cx: center.dx, cy: center.dy, scale: factor);
    _invalidate();
    live.notify();
  }

  /// Dokončení změny výběru: uložení.
  void commitSelection() {
    if (selected.isNotEmpty) onModified?.call(Set.of(selected));
  }

  void deleteSelection() {
    if (selected.isEmpty) return;
    final removed = selected.toList();
    selected.clear();
    final set = removed.toSet();
    strokes.removeWhere(set.contains);
    shapes.removeWhere(set.contains);
    _history.removeWhere(set.contains);
    selected.removeWhere(set.contains);
    _invalidate();
    onRemoved?.call(removed);
    onChanged?.call();
    live.notify();
  }

  void _selectDown(ui.Offset p) {
    final b = selectionBounds;
    if (b != null && b.inflate(12).contains(p)) {
      // Roh pro změnu velikosti; u malého výběru menší, aby šel i posunout.
      final corner = (b.size.shortestSide * 0.4).clamp(12.0, 36.0);
      if ((p - b.bottomRight).distance < corner) {
        _scaleAnchor = b.topLeft;
        _scaleLastDist = (b.bottomRight - b.topLeft).distance;
      } else {
        _dragLast = p;
      }
      return;
    }
    selected.clear();
    lassoDraft = [p];
    live.notify();
  }

  void _selectMove(ui.Offset p) {
    if (_dragLast != null) {
      final d = p - _dragLast!;
      _dragLast = p;
      transformInk(selected, dx: d.dx, dy: d.dy);
      _invalidate();
      live.notify();
    } else if (_scaleAnchor != null) {
      final dist = (p - _scaleAnchor!).distance;
      if (_scaleLastDist > 1 && dist > 4) {
        scaleSelection(dist / _scaleLastDist, _scaleAnchor!);
        _scaleLastDist = dist;
      }
    } else if (lassoDraft != null) {
      lassoDraft!.add(p);
      live.notify();
    }
  }

  void _selectUp() {
    if (_dragLast != null || _scaleAnchor != null) {
      _dragLast = null;
      _scaleAnchor = null;
      commitSelection();
      return;
    }
    final pts = lassoDraft;
    lassoDraft = null;
    if (pts != null && pts.length > 2) {
      final area = ui.Path()..addPolygon(pts, true);
      final r = area.getBounds();
      if (r.width > 4 && r.height > 4) {
        // Patří do lasa, když je uvnitř většina bodů tahu (nebo střed tvaru).
        for (final s in strokes) {
          final inside = s.points
              .where((q) => area.contains(ui.Offset(q.x, q.y)))
              .length;
          if (inside * 2 > s.points.length) selected.add(s);
        }
        for (final s in shapes) {
          final b = inkBounds(const [], [s]);
          if (b != null && area.contains(b.center)) selected.add(s);
        }
      }
    }
    live.notify();
  }

  /// Barva zvýrazňovače se kreslí průhledně.
  static const highlighterAlpha = 0x66;

  bool get isEmpty => strokes.isEmpty && shapes.isEmpty && current == null;

  static InkInput inputOf(PointerDeviceKind kind) => switch (kind) {
    PointerDeviceKind.stylus => InkInput.stylus,
    PointerDeviceKind.touch => InkInput.touch,
    PointerDeviceKind.mouse => InkInput.mouse,
    _ => InkInput.unknown,
  };

  /// Má tato událost kreslit? Pero a myš vždy, prst jen když je povolený.
  /// Místa, kde pero nekreslí, ale klepe (tlačítka tabulky).
  bool Function(ui.Offset p)? blockedAt;

  bool accepts(PointerEvent e) {
    if (e is PointerDownEvent && (blockedAt?.call(e.localPosition) ?? false)) {
      return false;
    }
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
    _activeKind = e.kind;
    if (tool == DrawTool.select && e.kind != PointerDeviceKind.invertedStylus) {
      _selectDown(e.localPosition);
      return;
    }
    if (e.kind == PointerDeviceKind.invertedStylus || tool == DrawTool.eraser) {
      _erase(e.localPosition);
      return;
    }
    if (tool != DrawTool.pen && tool != DrawTool.highlighter) {
      final p = _snapPoint(e.localPosition);
      currentShape = InkShape(
        kind: switch (tool) {
          DrawTool.arrow => ShapeKind.arrow,
          DrawTool.rect => ShapeKind.rect,
          DrawTool.circle => ShapeKind.circle,
          _ => ShapeKind.line,
        },
        x1: p.dx,
        y1: p.dy,
        x2: p.dx,
        y2: p.dy,
        color: color,
        width: width,
      );
      live.notify();
      return;
    }
    _strokeStart = e.timeStamp;
    final hl = tool == DrawTool.highlighter;
    current = InkStroke(
      color: hl ? _highlighterColor(color) : color,
      width: hl ? width * 6 : width,
      input: inputOf(e.kind),
      highlighter: hl,
    )..points.add(_point(e));
    predicted = const [];
    live.notify();
  }

  void pointerMove(PointerMoveEvent e) {
    if (e.pointer != _activePointer) return;
    if (tool == DrawTool.select && e.kind != PointerDeviceKind.invertedStylus) {
      _selectMove(e.localPosition);
      return;
    }
    if (e.kind == PointerDeviceKind.invertedStylus || tool == DrawTool.eraser) {
      _erase(e.localPosition);
      return;
    }
    final shape = currentShape;
    if (shape != null) {
      var end = _snapPoint(e.localPosition);
      if (shape.kind == ShapeKind.line || shape.kind == ShapeKind.arrow) {
        final a = snapAngle(shape.x1, shape.y1, end.dx, end.dy);
        end = ui.Offset(a.x, a.y);
      }
      currentShape = shape.withEnd(end.dx, end.dy);
      live.notify();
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
    if (tool == DrawTool.select) {
      _selectUp();
      return;
    }
    final shape = currentShape;
    currentShape = null;
    if (shape != null) {
      if (!shape.isDegenerate) {
        shapes.add(shape);
        _history.add(shape);
        _invalidate();
        onAdded?.call(shape);
        onChanged?.call();
      }
      live.notify();
      return;
    }
    final s = current;
    current = null;
    predicted = const [];
    if (s != null && s.points.isNotEmpty) {
      strokes.add(s);
      _history.add(s);
      _invalidate();
      onAdded?.call(s);
      onChanged?.call();
    }
    live.notify();
  }

  /// Zahodí rozepsaný tah prstem (přidal se druhý prst: posun stránky).
  void cancelTouch() {
    if (_activePointer == null || _activeKind != PointerDeviceKind.touch) {
      return;
    }
    _activePointer = null;
    current = null;
    currentShape = null;
    predicted = const [];
    live.notify();
  }

  void pointerCancel(PointerCancelEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    current = null;
    currentShape = null;
    predicted = const [];
    live.notify();
  }

  ui.Offset _snapPoint(ui.Offset p) {
    final g = gridStep;
    if (g == null) return p;
    return ui.Offset(snapToGrid(p.dx, g), snapToGrid(p.dy, g));
  }

  /// Zvýrazňovač je průhledný. K černé a šedé peru patří žlutý.
  static int _highlighterColor(int c) {
    final base = (c == 0xFF1A1A1A || c == 0xFF9E9E9E) ? 0xFFFFD600 : c;
    return (base & 0x00FFFFFF) | (highlighterAlpha << 24);
  }

  InkPoint _point(PointerEvent e) => InkPoint(
    e.localPosition.dx,
    e.localPosition.dy,
    pressureOf(e),
    (e.timeStamp - (_strokeStart ?? e.timeStamp)).inMicroseconds / 1000,
  );

  void _erase(ui.Offset p) {
    const r = 12.0;
    final removed = <Object>[
      ...strokes.where(
        (s) => s.points.any((q) {
          final dx = q.x - p.dx, dy = q.y - p.dy;
          return dx * dx + dy * dy < r * r;
        }),
      ),
      ...shapes.where((s) => s.distanceTo(p.dx, p.dy) < r),
    ];
    if (removed.isEmpty) return;
    final set = removed.toSet();
    strokes.removeWhere(set.contains);
    shapes.removeWhere(set.contains);
    _history.removeWhere(set.contains);
    _invalidate();
    onRemoved?.call(removed);
    onChanged?.call();
  }

  void clear() {
    final removed = <Object>[...strokes, ...shapes];
    strokes.clear();
    shapes.clear();
    _history.clear();
    current = null;
    _invalidate();
    onRemoved?.call(removed);
    onChanged?.call();
    live.notify();
  }

  /// Odebere konkrétní tah nebo tvar (Zpět na stránce). Vrátí `false`,
  /// když už na stránce není (třeba ho mezitím smazala guma).
  bool removeItem(Object item) {
    if (!strokes.contains(item) && !shapes.contains(item)) return false;
    strokes.remove(item);
    shapes.remove(item);
    _history.remove(item);
    _invalidate();
    onRemoved?.call([item]);
    onChanged?.call();
    return true;
  }

  /// Překreslí hotové tahy po změně zvenku (posun obsahu stránky).
  void refresh() => _invalidate();

  void undo() {
    if (_history.isEmpty) return;
    final last = _history.removeLast();
    strokes.remove(last);
    shapes.remove(last);
    _invalidate();
    onRemoved?.call([last]);
    onChanged?.call();
  }

  /// Přidá hotové tahy najednou (zátěžový test).
  void addAll(Iterable<InkStroke> more) {
    strokes.addAll(more);
    _history.addAll(more);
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
    for (final s in shapes) {
      paintShape(canvas, s);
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
  if (s.highlighter) {
    paint
      ..strokeCap = ui.StrokeCap.square
      ..strokeWidth = s.width;
  }

  if (pts.length == 1) {
    final p = pts.first;
    canvas.drawCircle(
      ui.Offset(p.x, p.y),
      s.widthAt(p.pressure) / 2,
      paint..style = ui.PaintingStyle.fill,
    );
    return;
  }

  if (s.input != InkInput.stylus || s.highlighter) {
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

/// Vykreslí geometrický tvar.
void paintShape(ui.Canvas canvas, InkShape s) {
  final paint = ui.Paint()
    ..color = ui.Color(s.color)
    ..strokeWidth = s.width
    ..strokeCap = ui.StrokeCap.round
    ..strokeJoin = ui.StrokeJoin.round
    ..style = ui.PaintingStyle.stroke
    ..isAntiAlias = true;
  final a = ui.Offset(s.x1, s.y1), b = ui.Offset(s.x2, s.y2);
  switch (s.kind) {
    case ShapeKind.line:
      canvas.drawLine(a, b, paint);
    case ShapeKind.arrow:
      canvas.drawLine(a, b, paint);
      final d = b - a;
      if (d.distance < 1) return;
      final head = math.max(10.0, s.width * 4);
      final ang = d.direction;
      for (final side in [-1, 1]) {
        final t = ang + math.pi + side * 0.45;
        canvas.drawLine(
          b,
          b + ui.Offset(math.cos(t) * head, math.sin(t) * head),
          paint,
        );
      }
    case ShapeKind.rect:
      canvas.drawRect(ui.Rect.fromPoints(a, b), paint);
    case ShapeKind.circle:
      canvas.drawCircle(a, s.radius, paint);
  }
}
