import 'dart:async';

import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../ink/ink_canvas.dart';
import '../ink/ink_controller.dart';

/// Blok kresby: tahy pera uložené jako vektory v datech bloku.
///
/// Prototyp ukládá tahy přímo do bloku. Ve Firestore půjdou do
/// podkolekce `ink` po dávkách (architektura kap. 6.1).
class DrawingBlockView extends StatefulWidget {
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
  State<DrawingBlockView> createState() => _DrawingBlockViewState();
}

class _DrawingBlockViewState extends State<DrawingBlockView> {
  late final InkController _ink;
  Timer? _debounce;
  late double _height;

  @override
  void initState() {
    super.initState();
    final raw = (widget.block.data['strokes'] as List?) ?? const [];
    _ink =
        InkController(
            strokes: [
              for (final s in raw)
                InkStroke.fromJson(Map<String, Object?>.from(s as Map)),
            ],
          )
          ..fingerDraws = widget.fingerDraws
          ..onChanged = _scheduleSave;
    _height =
        (widget.block.data['height'] as num?)?.toDouble() ??
        DrawingBlockView.defaultHeight;
  }

  @override
  void didUpdateWidget(DrawingBlockView old) {
    super.didUpdateWidget(old);
    _ink.fingerDraws = widget.fingerDraws;
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _save);
  }

  void _save() {
    widget.onChanged({
      ...widget.block.data,
      'height': _height,
      'strokes': [for (final s in _ink.strokes) s.toJson()],
    });
  }

  @override
  void dispose() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      _save();
    }
    _ink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: _height,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.black12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: InkCanvas(controller: _ink, paper: widget.paper),
        ),
        // Úchyt pro změnu výšky kresby.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) => setState(
            () => _height = (_height + d.delta.dy).clamp(120.0, 2000.0),
          ),
          onVerticalDragEnd: (_) => _save(),
          child: const SizedBox(
            height: 20,
            child: Center(
              child: Icon(Icons.drag_handle, size: 18, color: Colors.black38),
            ),
          ),
        ),
      ],
    );
  }
}
