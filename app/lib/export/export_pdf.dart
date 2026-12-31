import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart' as m;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../blocks/table_block.dart';
import '../blocks/wrapped_text.dart';
import '../page/ink_clusters.dart';
import '../page/obstacles.dart';
import '../page/page_layout.dart';
import 'export_data.dart';

/// Export sešitu do PDF (A4 na výšku). Stránka sešitu se zmenší na šířku
/// listu a rozdělí na listy pod sebou; rukopis je vektorově, text jde
/// v PDF označit a hledat.
Future<Uint8List> exportPdf(ExportData d) async {
  final regularData = await rootBundle.load(
    'assets/fonts/NotoSans-Regular.ttf',
  );
  final regular = pw.Font.ttf(regularData);
  // Řádky se lámou podle šířek písma v PDF, ne podle písma na obrazovce.
  final metrics = PdfTtfFont(PdfDocument(), regularData);
  double measure(String s) =>
      metrics.stringMetrics(s).advanceWidth * PageLayout.textSize;
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
  );
  const format = PdfPageFormat.a4;
  final k = format.width / PageLayout.width; // body PDF na jednotku stránky
  final pageUnits = format.height / k;
  final total = d.contentBottom;
  final pages = (total / pageUnits).ceil().clamp(1, 500);
  final paper = d.notebook.background;
  final obstacles = obstacleRects(d.blocks);

  final doc = pw.Document(title: d.notebook.title, creator: 'Sešit');
  for (var p = 0; p < pages; p++) {
    final top = p * pageUnits;
    bool visible(double y0, double y1) => y1 > top && y0 < top + pageUnits;
    final children = <pw.Widget>[];

    pw.Widget at(double x, double y, pw.Widget child) =>
        pw.Positioned(left: x * k, top: (y - top) * k, child: child);

    // Text, tabulky, fotky.
    for (final b in d.blocks) {
      final x = (b.data['x'] as num).toDouble();
      final y = (b.data['y'] as num).toDouble();
      switch (b.type) {
        case BlockType.text:
          final w =
              (b.data['w'] as num?)?.toDouble() ?? PageLayout.defaultTextWidth;
          const style = m.TextStyle(
            fontSize: PageLayout.textSize,
            height: 1.45,
          );
          const lh = PageLayout.textSize * 1.45;
          final lines = layoutWrapped(
            text: b.text,
            style: style,
            width: w,
            lineHeight: lh,
            obstacles: obstaclesFor(obstacles, x, y, w),
            measureWith: measure,
          );
          for (final l in lines) {
            final ly = y + l.offset.dy;
            if (!visible(ly, ly + lh)) continue;
            children.add(
              at(
                x + l.offset.dx,
                ly,
                pw.Text(
                  l.text,
                  style: pw.TextStyle(
                    font: regular,
                    fontSize: PageLayout.textSize * k,
                  ),
                ),
              ),
            );
          }
        case BlockType.photo:
          final w = (b.data['w'] as num?)?.toDouble() ?? 400;
          final h = (b.data['h'] as num?)?.toDouble() ?? 300;
          if (!visible(y, y + h)) continue;
          children.add(
            at(
              x,
              y,
              pw.SizedBox(
                width: w * k,
                height: h * k,
                child: pw.Image(
                  pw.MemoryImage(d.photos[b.id]!),
                  fit: pw.BoxFit.fill,
                ),
              ),
            ),
          );
        case BlockType.table:
          final size = TableBlockView.sizeOf(b) * PageLayout.tableScale;
          if (!visible(y, y + size.height)) continue;
          children.add(at(x, y, _table(b, k, regular, bold, paper)));
        default:
          break;
      }
    }

    // Rukopis a tvary vektorově, přepis v okraji.
    for (final c in d.clusters) {
      final r = c.bounds;
      if (r == null || !visible(r.top - 10, r.bottom + 10)) continue;
      children.add(
        pw.Positioned.fill(
          child: pw.CustomPaint(
            painter: (canvas, size) => _paintInk(canvas, size, c, k, top),
          ),
        ),
      );
      if (c.recognized.isNotEmpty && visible(r.top, r.top + 30)) {
        children.add(
          at(
            PageLayout.marginX + 10,
            r.top,
            pw.SizedBox(
              width: (PageLayout.width - PageLayout.marginX - 18) * k,
              child: pw.Text(
                c.recognized,
                style: pw.TextStyle(
                  font: regular,
                  fontSize: PageLayout.transcriptSize * k,
                  color: PdfColor.fromInt(0xFF2E7D32),
                ),
              ),
            ),
          ),
        );
      }
    }

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(
          children: [
            if (paper != null)
              pw.Positioned.fill(
                child: pw.Container(color: PdfColor.fromInt(paper)),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
  return doc.save();
}

void _paintInk(
  PdfGraphics canvas,
  PdfPoint size,
  InkCluster cluster,
  double k,
  double top,
) {
  // PDF má počátek vlevo dole, stránka sešitu vlevo nahoře.
  double px(double x) => x * k;
  double py(double y) => size.y - (y - top) * k;
  canvas
    ..setLineCap(PdfLineCap.round)
    ..setLineJoin(PdfLineJoin.round);
  for (final s in cluster.strokes) {
    if (s.points.isEmpty) continue;
    final color = s.color;
    final alpha = ((color >> 24) & 0xFF) / 255;
    canvas
      ..saveContext()
      ..setGraphicState(PdfGraphicState(opacity: alpha))
      ..setStrokeColor(PdfColor.fromInt(color | 0xFF000000))
      ..setFillColor(PdfColor.fromInt(color | 0xFF000000));
    if (s.highlighter) canvas.setLineCap(PdfLineCap.butt);
    final pts = s.points;
    if (pts.length == 1) {
      final r = s.widthAt(pts.first.pressure) / 2 * k;
      canvas
        ..drawEllipse(px(pts.first.x), py(pts.first.y), r, r)
        ..fillPath();
    } else if (s.input != InkInput.stylus || s.highlighter) {
      canvas
        ..setLineWidth(s.width * k)
        ..moveTo(px(pts.first.x), py(pts.first.y));
      for (final p in pts.skip(1)) {
        canvas.lineTo(px(p.x), py(p.y));
      }
      canvas.strokePath();
    } else {
      for (var i = 1; i < pts.length; i++) {
        final a = pts[i - 1], b = pts[i];
        canvas
          ..setLineWidth(s.widthAt((a.pressure + b.pressure) / 2) * k)
          ..moveTo(px(a.x), py(a.y))
          ..lineTo(px(b.x), py(b.y))
          ..strokePath();
      }
    }
    canvas.restoreContext();
  }
  for (final s in cluster.shapes) {
    canvas
      ..saveContext()
      ..setStrokeColor(PdfColor.fromInt(s.color | 0xFF000000))
      ..setLineWidth(s.width * k);
    switch (s.kind) {
      case ShapeKind.line:
      case ShapeKind.arrow:
        canvas
          ..moveTo(px(s.x1), py(s.y1))
          ..lineTo(px(s.x2), py(s.y2))
          ..strokePath();
        if (s.kind == ShapeKind.arrow) {
          final dx = s.x2 - s.x1, dy = s.y2 - s.y1;
          final len = (dx * dx + dy * dy);
          if (len > 1) {
            final ang = m.Offset(dx, dy).direction;
            final head = (s.width * 4).clamp(10.0, 1000.0);
            for (final side in [-1, 1]) {
              final t = ang + 3.141592653589793 + side * 0.45;
              canvas
                ..moveTo(px(s.x2), py(s.y2))
                ..lineTo(px(s.x2 + head * _cos(t)), py(s.y2 + head * _sin(t)))
                ..strokePath();
            }
          }
        }
      case ShapeKind.rect:
        final l = s.x1 < s.x2 ? s.x1 : s.x2;
        final b = s.y1 > s.y2 ? s.y1 : s.y2;
        canvas
          ..drawRect(
            px(l),
            py(b),
            (s.x2 - s.x1).abs() * k,
            (s.y2 - s.y1).abs() * k,
          )
          ..strokePath();
      case ShapeKind.circle:
        canvas
          ..drawEllipse(px(s.x1), py(s.y1), s.radius * k, s.radius * k)
          ..strokePath();
    }
    canvas.restoreContext();
  }
}

double _cos(double t) => m.Offset.fromDirection(t).dx;
double _sin(double t) => m.Offset.fromDirection(t).dy;

pw.Widget _table(Block b, double k, pw.Font regular, pw.Font bold, int? paper) {
  final rows = (b.data['rows'] as num?)?.toInt() ?? 3;
  final cols = (b.data['cols'] as num?)?.toInt() ?? 3;
  final cells = <String, String>{
    for (final e in ((b.data['cells'] as Map?) ?? const {}).entries)
      e.key as String: e.value as String,
  };
  final fmt = <String, CellFormat>{
    for (final e in ((b.data['fmt'] as Map?) ?? const {}).entries)
      e.key as String: CellFormat.fromJson(
        (e.value as Map).cast<String, Object?>(),
      ),
  };
  final sheet = Sheet(cells);
  final s = PageLayout.tableScale * k;
  final cw = TableBlockView.cellWidth * s, ch = TableBlockView.cellHeight * s;
  final opacity = TableBlockView.opacityOf(b);
  final bg = PdfColor.fromInt(paper ?? 0xFFFFFFFF);
  final border = pw.BorderSide(color: PdfColors.grey500, width: 0.5);
  return pw.Container(
    color: opacity > 0 ? PdfColor(bg.red, bg.green, bg.blue, opacity) : null,
    decoration: null,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var r = 0; r < rows; r++)
          pw.Row(
            children: [
              for (var c = 0; c < cols; c++)
                () {
                  final addr = cellAddress(c, r);
                  final f = fmt[addr] ?? const CellFormat();
                  final v = sheet.valueOf(addr);
                  final align = switch (f.align) {
                    CellAlign.left => pw.Alignment.centerLeft,
                    CellAlign.center => pw.Alignment.center,
                    CellAlign.right => pw.Alignment.centerRight,
                    CellAlign.auto =>
                      v is NumberValue
                          ? pw.Alignment.centerRight
                          : pw.Alignment.centerLeft,
                  };
                  return pw.Container(
                    width: cw,
                    height: ch,
                    alignment: align,
                    padding: pw.EdgeInsets.symmetric(horizontal: 6 * s),
                    decoration: pw.BoxDecoration(
                      color: f.fill == null ? null : PdfColor.fromInt(f.fill!),
                      border: pw.Border(
                        left: border,
                        top: border,
                        right: c == cols - 1 ? border : pw.BorderSide.none,
                        bottom: r == rows - 1 ? border : pw.BorderSide.none,
                      ),
                    ),
                    child: pw.Text(
                      f.display(v),
                      maxLines: 1,
                      style: pw.TextStyle(
                        font: f.bold ? bold : regular,
                        fontSize: 14 * s,
                        color: f.color == null
                            ? PdfColors.black
                            : PdfColor.fromInt(f.color!),
                      ),
                    ),
                  );
                }(),
            ],
          ),
      ],
    ),
  );
}
