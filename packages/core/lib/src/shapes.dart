/// Geometrické tvary v kresbě (architektura kap. 7.1).
///
/// Ukládají se parametry tvaru, ne body čáry, takže jdou později upravit.
library;

import 'dart:math' as math;

import 'ink.dart';

enum ShapeKind { line, arrow, rect, circle }

class InkShape {
  InkShape({
    required this.kind,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.color,
    required this.width,
  });

  final ShapeKind kind;

  /// Úsečka a šipka: začátek a konec. Obdélník: protilehlé rohy.
  /// Kružnice: střed a bod na obvodu. Měnitelné kvůli posunu a změně
  /// velikosti výběru.
  double x1, y1, x2, y2;
  final int color;
  final double width;

  double get radius => math.sqrt(math.pow(x2 - x1, 2) + math.pow(y2 - y1, 2));

  InkShape withEnd(double x, double y) => InkShape(
    kind: kind,
    x1: x1,
    y1: y1,
    x2: x,
    y2: y,
    color: color,
    width: width,
  );

  /// Je tvar tak malý, že jde nejspíš o omylem klepnutí?
  bool get isDegenerate => (x2 - x1).abs() < 2 && (y2 - y1).abs() < 2;

  /// Nejmenší vzdálenost bodu od obrysu tvaru (pro gumu).
  double distanceTo(double px, double py) {
    switch (kind) {
      case ShapeKind.line:
      case ShapeKind.arrow:
        return _segDist(px, py, x1, y1, x2, y2);
      case ShapeKind.rect:
        return [
          _segDist(px, py, x1, y1, x2, y1),
          _segDist(px, py, x2, y1, x2, y2),
          _segDist(px, py, x2, y2, x1, y2),
          _segDist(px, py, x1, y2, x1, y1),
        ].reduce(math.min);
      case ShapeKind.circle:
        final d = math.sqrt(math.pow(px - x1, 2) + math.pow(py - y1, 2));
        return (d - radius).abs();
    }
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'p': [x1, y1, x2, y2],
    'color': color,
    'width': width,
  };

  factory InkShape.fromJson(Map<String, Object?> j) {
    final p = [for (final v in (j['p'] as List)) (v as num).toDouble()];
    return InkShape(
      kind: ShapeKind.values.firstWhere(
        (k) => k.name == j['kind'],
        orElse: () => ShapeKind.line,
      ),
      x1: p[0],
      y1: p[1],
      x2: p[2],
      y2: p[3],
      color: (j['color'] as num).toInt(),
      width: (j['width'] as num).toDouble(),
    );
  }
}

double _segDist(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  var t = len2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / len2;
  t = t.clamp(0.0, 1.0);
  final cx = ax + t * dx, cy = ay + t * dy;
  return math.sqrt(math.pow(px - cx, 2) + math.pow(py - cy, 2));
}

/// Přichytí souřadnici na mřížku s krokem [step].
double snapToGrid(double v, double step) => (v / step).round() * step;

/// Natočí konec úsečky z ([x1], [y1]) na nejbližší násobek [degrees]
/// stupňů a zachová délku.
({double x, double y}) snapAngle(
  double x1,
  double y1,
  double x2,
  double y2, {
  double degrees = 15,
}) {
  final dx = x2 - x1, dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  if (len == 0) return (x: x2, y: y2);
  final step = degrees * math.pi / 180;
  final a = (math.atan2(dy, dx) / step).round() * step;
  return (x: x1 + len * math.cos(a), y: y1 + len * math.sin(a));
}

/// Posune a zvětší tahy a tvary kolem bodu ([cx], [cy]) faktorem [scale]
/// a pak posune o ([dx], [dy]). Mění je na místě.
void transformInk(
  Iterable<Object> items, {
  double cx = 0,
  double cy = 0,
  double scale = 1,
  double dx = 0,
  double dy = 0,
}) {
  double tx(double x) => cx + (x - cx) * scale + dx;
  double ty(double y) => cy + (y - cy) * scale + dy;
  for (final it in items) {
    if (it is InkShape) {
      it
        ..x1 = tx(it.x1)
        ..y1 = ty(it.y1)
        ..x2 = tx(it.x2)
        ..y2 = ty(it.y2);
    } else if (it is InkStroke) {
      final pts = [
        for (final p in it.points) InkPoint(tx(p.x), ty(p.y), p.pressure, p.t),
      ];
      it.points
        ..clear()
        ..addAll(pts);
    }
  }
}
