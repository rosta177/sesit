import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

/// Barvy pro označení sešitu.
const notebookColors = <int>[
  0xFF1E88E5,
  0xFF43A047,
  0xFFE53935,
  0xFFFB8C00,
  0xFF8E24AA,
  0xFF00897B,
  0xFF6D4C41,
  0xFF546E7A,
  0xFFD81B60,
  0xFFFDD835,
];

/// Barvy pozadí sešitu (`null` = bílé).
const backgroundColors = <int?>[
  null,
  0xFFFFF8E1,
  0xFFE8F5E9,
  0xFFE3F2FD,
  0xFFFCE4EC,
  0xFFF3E5F5,
];

const paperNames = {
  Paper.plain: 'Čistý',
  Paper.grid: 'Čtverečkovaný',
  Paper.lined: 'Linkovaný',
};

class NotebookSettings {
  const NotebookSettings(this.title, this.color, this.paper, this.background);
  final String title;
  final int color;
  final Paper paper;
  final int? background;
}

/// Dialog pro nový sešit nebo úpravu vlastností existujícího.
Future<NotebookSettings?> showNotebookDialog(
  BuildContext context, {
  Notebook? initial,
}) {
  return showDialog<NotebookSettings>(
    context: context,
    builder: (_) => _NotebookDialog(initial: initial),
  );
}

class _NotebookDialog extends StatefulWidget {
  const _NotebookDialog({this.initial});
  final Notebook? initial;

  @override
  State<_NotebookDialog> createState() => _NotebookDialogState();
}

class _NotebookDialogState extends State<_NotebookDialog> {
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late int _color = widget.initial?.color ?? notebookColors.first;
  late Paper _paper = widget.initial?.paper ?? Paper.grid;
  late int? _background = widget.initial?.background;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _submit() {
    final t = _title.text.trim();
    Navigator.pop(
      context,
      NotebookSettings(
        t.isEmpty ? 'Nový sešit' : t,
        _color,
        _paper,
        _background,
      ),
    );
  }

  Widget _swatch(int? c, bool selected, VoidCallback onTap) => InkWell(
    onTap: onTap,
    customBorder: const CircleBorder(),
    child: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: Color(c ?? 0xFFFFFFFF),
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? Colors.black87 : Colors.black12,
          width: selected ? 3 : 1,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Nový sešit' : 'Vlastnosti sešitu'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _title,
              autofocus: widget.initial == null,
              decoration: const InputDecoration(labelText: 'Název'),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            const Text('Barva'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in notebookColors)
                  _swatch(c, c == _color, () => setState(() => _color = c)),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Pozadí'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in backgroundColors)
                  _swatch(
                    c,
                    c == _background,
                    () => setState(() => _background = c),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Papír pro nové kresby'),
            const SizedBox(height: 8),
            SegmentedButton<Paper>(
              segments: [
                for (final p in Paper.values)
                  ButtonSegment(value: p, label: Text(paperNames[p]!)),
              ],
              selected: {_paper},
              onSelectionChanged: (s) => setState(() => _paper = s.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Zrušit'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Uložit')),
      ],
    );
  }
}
