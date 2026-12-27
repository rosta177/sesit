import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

const _textColors = <int?>[
  null,
  0xFFC62828,
  0xFF1565C0,
  0xFF2E7D32,
  0xFFEF6C00,
];
const _fills = <int?>[null, 0xFFFFF59D, 0xFFC8E6C9, 0xFFBBDEFB, 0xFFFFCDD2];

/// Nastavení formátu buňky nebo sloupce; každá změna se hned použije.
class CellFormatSheet extends StatefulWidget {
  const CellFormatSheet({
    super.key,
    required this.title,
    required this.initial,
    required this.onChanged,
  });

  final String title;
  final CellFormat initial;
  final void Function(CellFormat f) onChanged;

  @override
  State<CellFormatSheet> createState() => _CellFormatSheetState();
}

class _CellFormatSheetState extends State<CellFormatSheet> {
  late CellFormat _f = widget.initial;

  void _set(CellFormat f) {
    setState(() => _f = f);
    widget.onChanged(f);
  }

  Widget _colors(List<int?> colors, int? selected, void Function(int?) on) =>
      Wrap(
        spacing: 8,
        children: [
          for (final c in colors)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => on(c),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c == null ? Colors.white : Color(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: c == selected ? 3 : 1,
                    color: c == selected ? Colors.black87 : Colors.black26,
                  ),
                ),
                child: c == null
                    ? const Icon(Icons.block, size: 18, color: Colors.black38)
                    : null,
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final dec = _f.decimals;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SegmentedButton<NumberKind>(
              segments: const [
                ButtonSegment(value: NumberKind.general, label: Text('Obecný')),
                ButtonSegment(value: NumberKind.number, label: Text('Číslo')),
                ButtonSegment(value: NumberKind.currency, label: Text('Kč')),
                ButtonSegment(value: NumberKind.percent, label: Text('%')),
                ButtonSegment(value: NumberKind.date, label: Text('Datum')),
              ],
              selected: {_f.kind},
              onSelectionChanged: (s) => _set(_f.copyWith(kind: s.first)),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Desetinná místa'),
                const SizedBox(width: 12),
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: dec == null || dec == 0
                      ? (dec == null
                            ? () => _set(_f.copyWith(decimals: () => 0))
                            : null)
                      : () => _set(_f.copyWith(decimals: () => dec - 1)),
                ),
                Text(dec == null ? 'auto' : '$dec'),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () =>
                      _set(_f.copyWith(decimals: () => (dec ?? 0) + 1)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                FilterChip(
                  label: const Text('Tučně'),
                  selected: _f.bold,
                  onSelected: (v) => _set(_f.copyWith(bold: v)),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: SegmentedButton<CellAlign>(
                    segments: const [
                      ButtonSegment(value: CellAlign.auto, label: Text('Auto')),
                      ButtonSegment(
                        value: CellAlign.left,
                        icon: Icon(Icons.format_align_left),
                      ),
                      ButtonSegment(
                        value: CellAlign.center,
                        icon: Icon(Icons.format_align_center),
                      ),
                      ButtonSegment(
                        value: CellAlign.right,
                        icon: Icon(Icons.format_align_right),
                      ),
                    ],
                    selected: {_f.align},
                    onSelectionChanged: (s) =>
                        _set(_f.copyWith(align: s.first)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Barva písma'),
            const SizedBox(height: 6),
            _colors(
              _textColors,
              _f.color,
              (c) => _set(_f.copyWith(color: () => c)),
            ),
            const SizedBox(height: 16),
            const Text('Výplň'),
            const SizedBox(height: 6),
            _colors(_fills, _f.fill, (c) => _set(_f.copyWith(fill: () => c))),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => _set(const CellFormat()),
              child: const Text('Zrušit formát'),
            ),
          ],
        ),
      ),
    );
  }
}
