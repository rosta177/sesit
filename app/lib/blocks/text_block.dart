import 'dart:async';

import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

/// Textový blok. Prototyp používá prostý text; editor s formátováním
/// (flutter_quill nebo appflowy_editor) se vybere v etapě 1.
class TextBlockView extends StatefulWidget {
  const TextBlockView({
    super.key,
    required this.block,
    required this.onChanged,
    this.autofocus = false,
    this.onEmptyBlur,
    this.fontSize,
  });

  final Block block;
  final void Function(Map<String, Object?> data) onChanged;
  final bool autofocus;

  /// Volá se, když pole ztratí fokus a je prázdné (smaže se).
  final VoidCallback? onEmptyBlur;

  /// Velikost písma, `null` = podle motivu.
  final double? fontSize;

  @override
  State<TextBlockView> createState() => _TextBlockViewState();
}

class _TextBlockViewState extends State<TextBlockView> {
  late final _controller = TextEditingController(text: widget.block.text);
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void didUpdateWidget(TextBlockView old) {
    super.didUpdateWidget(old);
    // Změna z jiného zařízení se převezme, jen když tu uživatel zrovna nepíše.
    if (!_focus.hasFocus && widget.block.text != _controller.text) {
      _controller.text = widget.block.text;
    }
  }

  void _onText(String t) {
    // Ukládá se ~1 s po poslední změně, ne po každém písmenu (kap. 19).
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _save);
  }

  void _save() {
    if (_controller.text != widget.block.text) {
      widget.onChanged({...widget.block.data, 'text': _controller.text});
    }
  }

  @override
  void dispose() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      _save();
    }
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      onChanged: _onText,
      // Systémový převod psaní perem na text v políčku se vypíná: rukopis
      // patří do bloku kresby, kde zůstane a přepis se k němu přidá.
      stylusHandwritingEnabled: false,
      onTapOutside: (_) {
        _focus.unfocus();
        _save();
        if (_controller.text.trim().isEmpty) widget.onEmptyBlur?.call();
      },
      style: Theme.of(context).textTheme.bodyLarge
          ?.copyWith(height: 1.45, fontSize: widget.fontSize),
      decoration: const InputDecoration(
        border: InputBorder.none,
        hintText: 'Pište nebo diktujte…',
        isCollapsed: true,
        contentPadding: EdgeInsets.symmetric(vertical: 8),
      ),
    );
  }
}
