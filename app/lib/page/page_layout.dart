import 'dart:ui';

import 'package:core/core.dart';

/// Rozměry stránky v jednotkách stránky. Stránka má pevnou šířku, na
/// obrazovce se zvětší nebo zmenší na šířku okna, takže zápis vypadá
/// stejně na telefonu, tabletu i počítači.
abstract final class PageLayout {
  static const double width = 1000;

  /// Svislá čára okraje. Vpravo od ní je přepis rukopisu.
  static const double marginX = 790;
  static const double contentLeft = 24;
  static const double defaultTextWidth = marginX - contentLeft - 24;

  /// Volné místo pod posledním zápisem, aby bylo kam psát dál.
  static const double freeSpaceBelow = 900;
  static const double gridStep = 20;

  /// Velikost strojového písma a přepisu v jednotkách stránky.
  static const double textSize = 22;
  static const double transcriptSize = 18;

  /// Tabulka se ve stránce zvětší, aby byla čitelná jako text.
  static const double tableScale = 1.4;
}

/// Je blok položený ve volné stránce? Starší bloky z doby, kdy byl sešit
/// seznam bloků pod sebou, se při otevření rozmístí na stránku.
bool isPlaced(Block b) => switch (b.type) {
  BlockType.drawing => b.data['page'] == true,
  _ => b.data['x'] is num && b.data['y'] is num,
};

/// Ohraničení kresby (shluku tahů) na stránce.
Rect? inkBounds(List<InkStroke> strokes, List<InkShape> shapes) {
  Rect? r;
  void add(Rect x) => r = r == null ? x : r!.expandToInclude(x);
  for (final s in strokes) {
    if (s.points.isEmpty) continue;
    final b = strokeBounds(s);
    add(Rect.fromLTRB(b.left, b.top, b.right, b.bottom));
  }
  for (final s in shapes) {
    add(
      s.kind == ShapeKind.circle
          ? Rect.fromCircle(center: Offset(s.x1, s.y1), radius: s.radius)
          : Rect.fromPoints(Offset(s.x1, s.y1), Offset(s.x2, s.y2)),
    );
  }
  return r;
}

/// Rozmístí starší bloky (bez polohy) pod sebe na stránku a vrátí nová
/// data bloků, která je potřeba uložit. [startY] je první volná výška.
Map<String, Map<String, Object?>> layoutLegacyBlocks(
  List<Block> blocks, {
  double startY = 40,
}) {
  final out = <String, Map<String, Object?>>{};
  var y = startY;
  for (final b in blocks) {
    if (isPlaced(b)) continue;
    switch (b.type) {
      case BlockType.text:
        final lines = '\n'.allMatches(b.text).length + 1 + b.text.length ~/ 70;
        out[b.id] = {
          ...b.data,
          'x': PageLayout.contentLeft,
          'y': y,
          'w': PageLayout.defaultTextWidth,
        };
        y += lines * PageLayout.textSize * 1.5 + 32;
      case BlockType.table:
        final rows = (b.data['rows'] as num?)?.toInt() ?? 3;
        out[b.id] = {...b.data, 'x': PageLayout.contentLeft, 'y': y};
        y += (rows + 1) * 40 * PageLayout.tableScale + 80;
      case BlockType.drawing:
        final height = (b.data['height'] as num?)?.toDouble() ?? 320;
        final dx = PageLayout.contentLeft, dy = y;
        final strokes = [
          for (final s in (b.data['strokes'] as List?) ?? const [])
            InkStroke.fromJson(Map<String, Object?>.from(s as Map)),
        ];
        final shapes = [
          for (final s in (b.data['shapes'] as List?) ?? const [])
            InkShape.fromJson(Map<String, Object?>.from(s as Map)),
        ];
        out[b.id] = {
          ...b.data,
          'page': true,
          'strokes': [
            for (final s in strokes)
              InkStroke(
                color: s.color,
                width: s.width,
                input: s.input,
                highlighter: s.highlighter,
                points: [
                  for (final p in s.points)
                    InkPoint(p.x + dx, p.y + dy, p.pressure, p.t),
                ],
              ).toJson(),
          ],
          'shapes': [
            for (final s in shapes)
              InkShape(
                kind: s.kind,
                x1: s.x1 + dx,
                y1: s.y1 + dy,
                x2: s.x2 + dx,
                y2: s.y2 + dy,
                color: s.color,
                width: s.width,
              ).toJson(),
          ],
        };
        y += height + 32;
      default:
        out[b.id] = {...b.data, 'x': PageLayout.contentLeft, 'y': y};
        y += 120;
    }
  }
  return out;
}
