import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../ink/handwriting.dart';
import '../ink/ink_canvas.dart';
import '../ink/ink_controller.dart';
import '../ink/paper.dart';
import '../features/notebooks/notebook_dialog.dart' show paperNames;

/// Blok kresby: tahy pera uložené jako vektory v datech bloku.
///
/// Rukopis zůstává hlavním obsahem. Převedený text se uloží k bloku jako
/// sbalitelný popisek pod kresbou (`recognizedText`) a slouží pro hledání.
/// Ručně opravený popisek se už automaticky nepřepisuje (`recognizedEdited`).
///
/// Prototyp ukládá tahy přímo do bloku. Ve Firestore půjdou do
/// podkolekce `ink` po dávkách (architektura kap. 6.1).
class DrawingBlockView extends ConsumerStatefulWidget {
  const DrawingBlockView({
    super.key,
    required this.block,
    required this.paper,
    required this.fingerDraws,
    required this.onChanged,
  });

  final Block block;
  final Paper paper;
  final bool fingerDraws;
  final void Function(Map<String, Object?> data) onChanged;

  static const double defaultHeight = 320;

  @override
  ConsumerState<DrawingBlockView> createState() => _DrawingBlockViewState();
}

class _DrawingBlockViewState extends ConsumerState<DrawingBlockView> {
  late final InkController _ink;
  Timer? _saveTimer;
  Timer? _recognizeTimer;
  late double _height;
  late Paper _paper;
  late String _recognized;
  late bool _edited;
  late bool _captionOpen;
  bool _recognizing = false;
  int _strokeVersion = 0;

  @override
  void initState() {
    super.initState();
    final d = widget.block.data;
    final raw = (d['strokes'] as List?) ?? const [];
    final rawShapes = (d['shapes'] as List?) ?? const [];
    final tool = ref.read(inkToolProvider);
    // Papír patří kresbě. Starší kresba bez uloženého papíru si při otevření
    // zapamatuje papír sešitu, aby ji pozdější změna sešitu už neměnila.
    final storedPaper = Paper.values.where((p) => p.name == d['paper']);
    _paper = storedPaper.isEmpty ? widget.paper : storedPaper.first;
    _ink =
        InkController(
            strokes: [
              for (final s in raw)
                InkStroke.fromJson(Map<String, Object?>.from(s as Map)),
            ],
            shapes: [
              for (final s in rawShapes)
                InkShape.fromJson(Map<String, Object?>.from(s as Map)),
            ],
          )
          ..fingerDraws = widget.fingerDraws
          ..color = tool.color
          ..width = tool.width
          ..tool = tool.tool
          ..gridStep = _gridFor(_paper)
          ..onChanged = _onInkChanged;
    if (storedPaper.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _save();
      });
    }
    _height =
        (d['height'] as num?)?.toDouble() ?? DrawingBlockView.defaultHeight;
    _recognized = (d['recognizedText'] as String?) ?? '';
    _edited = (d['recognizedEdited'] as bool?) ?? false;
    _captionOpen = (d['captionOpen'] as bool?) ?? true;
  }

  @override
  void didUpdateWidget(DrawingBlockView old) {
    super.didUpdateWidget(old);
    _ink.fingerDraws = widget.fingerDraws;
  }

  static double? _gridFor(Paper p) =>
      p == Paper.grid ? PaperPainter.gridStep : null;

  void _setPaper(Paper p) {
    setState(() => _paper = p);
    _ink.gridStep = _gridFor(p);
    _save();
  }

  void _onInkChanged() {
    _strokeVersion++;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
    if (!_edited && HandwritingRecognizer.isSupported) {
      // Převod až po krátké pauze v psaní, ne po každém tahu.
      _recognizeTimer?.cancel();
      _recognizeTimer = Timer(const Duration(milliseconds: 1500), _recognize);
    }
  }

  Future<void> _recognize() async {
    if (!mounted) return;
    final version = _strokeVersion;
    setState(() => _recognizing = true);
    final text = await ref
        .read(handwritingProvider)
        .recognize(List.of(_ink.strokes));
    if (!mounted) return;
    setState(() => _recognizing = false);
    // Mezitím přibyl tah: výsledek je zastaralý, další převod už čeká.
    if (text == null || version != _strokeVersion || _edited) return;
    if (text != _recognized) {
      setState(() => _recognized = text);
      _save();
    }
  }

  void _save() {
    _saveTimer?.cancel();
    widget.onChanged({
      ...widget.block.data,
      'height': _height,
      'strokes': [for (final s in _ink.strokes) s.toJson()],
      'shapes': [for (final s in _ink.shapes) s.toJson()],
      'paper': _paper.name,
      'recognizedText': _recognized,
      'recognizedEdited': _edited,
      'captionOpen': _captionOpen,
    });
  }

  Future<void> _editCaption() async {
    final c = TextEditingController(text: _recognized);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Přepis rukopisu'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: null,
          decoration: const InputDecoration(
            helperText: 'Opravený přepis se už automaticky nepřepíše.',
          ),
        ),
        actions: [
          if (_edited)
            TextButton(
              onPressed: () => Navigator.pop(ctx, '\u0000auto'),
              child: const Text('Znovu převádět automaticky'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Uložit'),
          ),
        ],
      ),
    );
    c.dispose();
    if (result == null) return;
    if (result == '\u0000auto') {
      setState(() => _edited = false);
      _save();
      unawaited(_recognize());
      return;
    }
    setState(() {
      _recognized = result.trim();
      _edited = true;
    });
    _save();
  }

  @override
  void dispose() {
    _recognizeTimer?.cancel();
    if (_saveTimer?.isActive ?? false) _save();
    _ink.dispose();
    super.dispose();
  }

  Widget _caption(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(color: Colors.black54);
    final downloading = ref.read(handwritingProvider).downloading;
    return ValueListenableBuilder<bool>(
      valueListenable: downloading,
      builder: (context, isDownloading, _) {
        final String status;
        if (isDownloading) {
          status = 'Stahuji model češtiny pro převod rukopisu…';
        } else if (_recognizing && _recognized.isEmpty) {
          status = 'Převádím rukopis…';
        } else if (_recognized.isEmpty) {
          return const SizedBox.shrink();
        } else {
          status = '';
        }
        if (status.isNotEmpty) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Text(status, style: small),
          );
        }
        return InkWell(
          onTap: () {
            setState(() => _captionOpen = !_captionOpen);
            _save();
          },
          onLongPress: _editCaption,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 0, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _captionOpen ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                  color: Colors.black45,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _captionOpen
                      ? Text(
                          _recognized,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Colors.black87,
                          ),
                        )
                      : Text('Přepis rukopisu', style: small),
                ),
                IconButton(
                  tooltip: 'Opravit přepis',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  icon: const Icon(Icons.edit_outlined, color: Colors.black45),
                  onPressed: _editCaption,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Barva a tloušťka se berou z nástroje sešitu pro další tahy.
    ref.listen(inkToolProvider, (_, t) {
      _ink
        ..color = t.color
        ..width = t.width
        ..tool = t.tool;
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: _height,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.black12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: InkCanvas(controller: _ink, paper: _paper),
        ),
        _caption(context),
        Row(
          children: [
            IconButton(
              tooltip: 'Zpět',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: const Icon(Icons.undo, color: Colors.black45),
              onPressed: _ink.undo,
            ),
            PopupMenuButton<Paper>(
              tooltip: 'Papír kresby',
              initialValue: _paper,
              onSelected: _setPaper,
              itemBuilder: (_) => [
                for (final p in Paper.values)
                  PopupMenuItem(value: p, child: Text(paperNames[p]!)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.grid_4x4, size: 16, color: Colors.black45),
                    const SizedBox(width: 4),
                    Text(
                      paperNames[_paper]!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Úchyt pro změnu výšky kresby.
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (d) => setState(
                  () => _height = (_height + d.delta.dy).clamp(120.0, 2000.0),
                ),
                onVerticalDragEnd: (_) => _save(),
                child: const SizedBox(
                  height: 32,
                  child: Center(
                    child: Icon(
                      Icons.drag_handle,
                      size: 18,
                      color: Colors.black38,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 96),
          ],
        ),
      ],
    );
  }
}
