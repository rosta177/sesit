import 'package:material_ui/material_ui.dart';

/// Jeden řádek textu obtékajícího překážky: kde začíná a co obsahuje.
class WrappedLine {
  const WrappedLine(this.offset, this.text);

  final Offset offset;
  final String text;
}

/// Rozloží text do řádků šířky [width] tak, aby se vyhnul obdélníkům
/// [obstacles] (obrázky, tabulky). Na každém řádku se použije nejširší
/// volný úsek; když žádný není dost široký, řádek se přeskočí.
List<WrappedLine> layoutWrapped({
  required String text,
  required TextStyle style,
  required double width,
  required double lineHeight,
  List<Rect> obstacles = const [],
  double gap = 12,
  double minSegment = 80,
  double topPadding = 8,
  double Function(String s)? measureWith,
}) {
  final painter = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
  double measure(String s) {
    if (measureWith != null) return measureWith(s);
    painter.text = TextSpan(text: s, style: style);
    painter.layout();
    return painter.width;
  }

  (double, double)? segmentAt(double y) {
    final blocked = <(double, double)>[];
    for (final o in obstacles) {
      if (o.bottom + gap / 2 <= y || o.top - gap / 2 >= y + lineHeight) {
        continue;
      }
      blocked.add((o.left - gap, o.right + gap));
    }
    if (blocked.isEmpty) return (0, width);
    blocked.sort((a, b) => a.$1.compareTo(b.$1));
    (double, double)? best;
    var start = 0.0;
    void consider(double a, double b) {
      final s = a.clamp(0.0, width), e = b.clamp(0.0, width);
      if (e - s >= minSegment &&
          (best == null || e - s > best!.$2 - best!.$1)) {
        best = (s, e);
      }
    }

    for (final (l, r) in blocked) {
      consider(start, l);
      if (r > start) start = r;
    }
    consider(start, width);
    return best;
  }

  final lines = <WrappedLine>[];
  var y = topPadding;
  for (final paragraph in text.split('\n')) {
    final words = paragraph.split(' ');
    var i = 0;
    if (paragraph.isEmpty) {
      y += lineHeight;
      continue;
    }
    var guard = 0;
    while (i < words.length && guard++ < 10000) {
      final seg = segmentAt(y);
      if (seg == null) {
        y += lineHeight;
        continue;
      }
      final (left, right) = seg;
      final avail = right - left;
      var line = words[i];
      var j = i + 1;
      // Slovo delší než úsek se rozdělí po písmenech.
      if (measure(line) > avail) {
        var cut = line.length;
        while (cut > 1 && measure(line.substring(0, cut)) > avail) {
          cut--;
        }
        lines.add(WrappedLine(Offset(left, y), line.substring(0, cut)));
        words[i] = line.substring(cut);
        y += lineHeight;
        continue;
      }
      while (j < words.length && measure('$line ${words[j]}') <= avail) {
        line = '$line ${words[j]}';
        j++;
      }
      lines.add(WrappedLine(Offset(left, y), line));
      i = j;
      y += lineHeight;
    }
  }
  painter.dispose();
  return lines;
}

/// Text, který obtéká překážky. Jen zobrazení; upravuje se v [TextField].
class WrappedText extends StatelessWidget {
  const WrappedText({
    super.key,
    required this.text,
    required this.style,
    required this.width,
    required this.obstacles,
  });

  final String text;
  final TextStyle style;
  final double width;
  final List<Rect> obstacles;

  @override
  Widget build(BuildContext context) {
    final lh = (style.fontSize ?? 16) * (style.height ?? 1.45);
    final lines = layoutWrapped(
      text: text,
      style: style,
      width: width,
      lineHeight: lh,
      obstacles: obstacles,
    );
    final height = lines.isEmpty ? lh + 16 : lines.last.offset.dy + lh + 8;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          for (final l in lines)
            Positioned(
              left: l.offset.dx,
              top: l.offset.dy,
              child: Text(l.text, style: style, maxLines: 1, softWrap: false),
            ),
        ],
      ),
    );
  }
}
