import 'package:core/core.dart';
import 'package:go_router/go_router.dart' show GoRouterHelper;
import 'package:material_ui/material_ui.dart';

import '../../ink/ink_controller.dart';

/// Záznam bloku v přehledu nebo ve výsledcích hledání: barva a název
/// sešitu, čas a zkrácený obsah. Klepnutí otevře sešit na tomto bloku.
class BlockEntryTile extends StatelessWidget {
  const BlockEntryTile({super.key, required this.block, this.notebook});

  final Block block;
  final Notebook? notebook;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nb = notebook;
    final t = block.createdAt;
    final edited = block.updatedAt.difference(block.createdAt).inMinutes >= 5;
    final time = '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/sesit/${block.notebookId}?blok=${block.id}'),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: Color(nb?.color ?? 0xFF9E9E9E)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${nb?.title ?? '?'} · $time'
                        '${edited ? ' · upraveno ${_date(block.updatedAt)}' : ''}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _content(context),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _date(DateTime d) => '${d.day}. ${d.month}.';

  Widget _content(BuildContext context) {
    switch (block.type) {
      case BlockType.text:
        final text = block.text.trim();
        return Text(
          text.isEmpty ? '(prázdný text)' : text,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        );
      case BlockType.drawing:
        final recognized = ((block.data['recognizedText'] as String?) ?? '')
            .trim();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 90, child: DrawingThumbnail(block: block)),
            if (recognized.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  recognized,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        );
      case BlockType.table:
        final cells = {
          for (final e in ((block.data['cells'] as Map?) ?? const {}).entries)
            e.key as String: e.value as String,
        };
        final sheet = Sheet(cells);
        final rows = (block.data['rows'] as num?)?.toInt() ?? 0;
        final cols = (block.data['cols'] as num?)?.toInt() ?? 0;
        final lines = [
          for (var r = 0; r < rows && r < 4; r++)
            [
              for (var c = 0; c < cols && c < 6; c++)
                sheet.valueOf(cellAddress(c, r)).display,
            ].join('  |  '),
        ];
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.table_chart_outlined, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                lines.join('\n'),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      default:
        return Text('Blok typu ${block.type.name}');
    }
  }
}

/// Zmenšený náhled kresby, vykreslený z vektorů.
class DrawingThumbnail extends StatelessWidget {
  const DrawingThumbnail({super.key, required this.block});
  final Block block;

  @override
  Widget build(BuildContext context) {
    final strokes = [
      for (final s in (block.data['strokes'] as List?) ?? const [])
        InkStroke.fromJson(Map<String, Object?>.from(s as Map)),
    ];
    final shapes = [
      for (final s in (block.data['shapes'] as List?) ?? const [])
        InkShape.fromJson(Map<String, Object?>.from(s as Map)),
    ];
    if (strokes.isEmpty && shapes.isEmpty) {
      return const Align(
        alignment: Alignment.centerLeft,
        child: Text('(prázdná kresba)'),
      );
    }
    return CustomPaint(
      painter: _ThumbPainter(strokes, shapes),
      size: Size.infinite,
    );
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.strokes, this.shapes);
  final List<InkStroke> strokes;
  final List<InkShape> shapes;

  @override
  void paint(Canvas canvas, Size size) {
    var r = Rect.zero;
    var first = true;
    void add(Rect x) {
      r = first ? x : r.expandToInclude(x);
      first = false;
    }

    for (final s in strokes) {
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
    r = r.inflate(4);
    final scale = [
      size.width / r.width,
      size.height / r.height,
      1.0,
    ].reduce((a, b) => a < b ? a : b);
    canvas
      ..save()
      ..scale(scale)
      ..translate(-r.left, -r.top);
    for (final s in strokes) {
      paintStroke(canvas, s, const []);
    }
    for (final s in shapes) {
      paintShape(canvas, s);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.strokes != strokes || old.shapes != shapes;
}
