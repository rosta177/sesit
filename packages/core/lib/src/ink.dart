/// Model tahů pera (architektura kap. 7.1) a predikce bodů (kap. 7.3).
library;

import 'dart:math' as math;

/// Bod tahu: souřadnice v logických pixelech, tlak 0–1 a čas v ms
/// od začátku tahu.
class InkPoint {
  const InkPoint(this.x, this.y, this.pressure, this.t);

  final double x;
  final double y;
  final double pressure;
  final double t;

  List<double> toList() => [x, y, pressure, t];

  factory InkPoint.fromList(List<Object?> l) => InkPoint(
    (l[0]! as num).toDouble(),
    (l[1]! as num).toDouble(),
    (l[2]! as num).toDouble(),
    (l[3]! as num).toDouble(),
  );
}

/// Čím byl tah nakreslen.
enum InkInput { stylus, touch, mouse, unknown }

/// Jeden tah volnou rukou.
class InkStroke {
  InkStroke({
    required this.color,
    required this.width,
    required this.input,
    this.highlighter = false,
    List<InkPoint>? points,
  }) : points = points ?? [];

  final int color;

  /// Zvýrazňovač: průhledný, široký, konstantní tloušťka. Nepřevádí se
  /// na text.
  final bool highlighter;

  /// Základní tloušťka v logických pixelech (při tlaku 0,5).
  final double width;
  final InkInput input;
  final List<InkPoint> points;

  /// Tloušťka v bodě podle tlaku. Bez tlaku (myš, prst) je konstantní.
  double widthAt(double pressure) {
    if (input != InkInput.stylus || highlighter) return width;
    final p = pressure.clamp(0.0, 1.0);
    return width * (0.35 + 1.3 * p);
  }

  Map<String, Object?> toJson() => {
    'color': color,
    'width': width,
    'input': input.name,
    if (highlighter) 'hl': true,
    'points': [for (final p in points) ...p.toList()],
  };

  factory InkStroke.fromJson(Map<String, Object?> j) {
    final flat = (j['points'] as List?) ?? const [];
    final pts = <InkPoint>[];
    for (var i = 0; i + 3 < flat.length; i += 4) {
      pts.add(InkPoint.fromList(flat.sublist(i, i + 4)));
    }
    return InkStroke(
      color: (j['color'] as num).toInt(),
      width: (j['width'] as num).toDouble(),
      input: InkInput.values.firstWhere(
        (e) => e.name == j['input'],
        orElse: () => InkInput.unknown,
      ),
      highlighter: (j['hl'] as bool?) ?? false,
      points: pts,
    );
  }
}

/// Odhadne, kde bude hrot za [aheadMs] ms, z rychlosti posledních bodů.
///
/// Vrací prázdný seznam, když je bodů málo nebo se hrot nehýbe.
/// Odhad se omezuje na [maxDistance], aby při prudké změně směru
/// nevyletěl daleko od skutečného tahu.
List<InkPoint> predictPoints(
  List<InkPoint> points, {
  double aheadMs = 16,
  int count = 2,
  double maxDistance = 30,
}) {
  if (points.length < 3 || count <= 0) return const [];
  final last = points.last;
  // Rychlost z okna posledních ~24 ms, ať jeden zašuměný bod nerozhodí odhad.
  var i = points.length - 2;
  while (i > 0 && last.t - points[i].t < 24) {
    i--;
  }
  final ref = points[i];
  final dt = last.t - ref.t;
  if (dt <= 0) return const [];
  final vx = (last.x - ref.x) / dt;
  final vy = (last.y - ref.y) / dt;
  var dx = vx * aheadMs;
  var dy = vy * aheadMs;
  final dist = math.sqrt(dx * dx + dy * dy);
  if (dist < 0.5) return const [];
  if (dist > maxDistance) {
    dx *= maxDistance / dist;
    dy *= maxDistance / dist;
  }
  return [
    for (var k = 1; k <= count; k++)
      InkPoint(
        last.x + dx * k / count,
        last.y + dy * k / count,
        last.pressure,
        last.t + aheadMs * k / count,
      ),
  ];
}

/// Obdélník ohraničující tah.
({double top, double bottom, double left, double right}) strokeBounds(
  InkStroke s,
) {
  var top = double.infinity, bottom = -double.infinity;
  var left = double.infinity, right = -double.infinity;
  for (final p in s.points) {
    if (p.y < top) top = p.y;
    if (p.y > bottom) bottom = p.y;
    if (p.x < left) left = p.x;
    if (p.x > right) right = p.x;
  }
  return (top: top, bottom: bottom, left: left, right: right);
}

/// Rozdělí tahy do řádků textu podle svislé polohy.
///
/// Rozpoznávání rukopisu funguje nejlépe po jednotlivých řádcích. Tah patří
/// do řádku, když se jeho svislý střed vejde do svislého rozsahu řádku.
/// Řádky jsou seřazené shora dolů, tahy v řádku zleva doprava.
List<List<InkStroke>> groupStrokesIntoLines(List<InkStroke> strokes) {
  final items = [
    for (final s in strokes)
      if (s.points.isNotEmpty) (stroke: s, b: strokeBounds(s)),
  ];
  // Vyšší tahy první: určí výšku řádku, drobné tahy (tečky, háčky)
  // se k nim pak přidají.
  items.sort((a, b) => (b.b.bottom - b.b.top).compareTo(a.b.bottom - a.b.top));
  final lines = <({List<InkStroke> strokes, double top, double bottom})>[];
  for (final it in items) {
    final mid = (it.b.top + it.b.bottom) / 2;
    final h = it.b.bottom - it.b.top;
    var placed = false;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      // Malá rezerva nad řádkem pro háčky a čárky.
      final slack = (l.bottom - l.top) * 0.35;
      if (mid >= l.top - slack && mid <= l.bottom + slack) {
        l.strokes.add(it.stroke);
        // Řádek roste jen o tahy podobné výšky, ne o přes něj nakreslenou čáru.
        final grow = h <= (l.bottom - l.top) * 1.5;
        lines[i] = (
          strokes: l.strokes,
          top: grow && it.b.top < l.top ? it.b.top : l.top,
          bottom: grow && it.b.bottom > l.bottom ? it.b.bottom : l.bottom,
        );
        placed = true;
        break;
      }
    }
    if (!placed) {
      lines.add((strokes: [it.stroke], top: it.b.top, bottom: it.b.bottom));
    }
  }
  lines.sort((a, b) => a.top.compareTo(b.top));
  return [
    for (final l in lines)
      l.strokes
        ..sort((a, b) => strokeBounds(a).left.compareTo(strokeBounds(b).left)),
  ];
}
