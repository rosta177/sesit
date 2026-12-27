import 'dart:async';

import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'wrapped_text.dart';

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
    this.obstacles = const [],
    this.width,
  });

  final Block block;
  final void Function(Map<String, Object?> data) onChanged;
  final bool autofocus;

  /// Volá se, když pole ztratí fokus a je prázdné (smaže se).
  final VoidCallback? onEmptyBlur;

  /// Velikost písma, `null` = podle motivu.
  final double? fontSize;

  /// Obrázky a tabulky v souřadnicích bloku, které text obtéká.
  final List<Rect> obstacles;

  /// Šířka bloku, potřebná pro obtékání.
  final double? width;

  @override
  State<TextBlockView> createState() => _TextBlockViewState();
}

class _TextBlockViewState extends State<TextBlockView> {
  late final _controller = TextEditingController(text: widget.block.text);
  late final _focus = FocusNode()..addListener(_onFocus);
  Timer? _debounce;

  bool _editing = false;

  void _onFocus() => setState(() {
    if (!_focus.hasFocus) _editing = false;
  });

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
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(height: 1.45, fontSize: widget.fontSize);
    // Mimo úpravy text obtéká obrázky a tabulky; klepnutím se upravuje.
    if (!_editing &&
        !_focus.hasFocus &&
        widget.obstacles.isNotEmpty &&
        widget.width != null &&
        _controller.text.isNotEmpty &&
        style != null) {
      return GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        onTap: () {
          setState(() => _editing = true);
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _focus.requestFocus(),
          );
        },
        child: WrappedText(
          text: _controller.text,
          style: style,
          width: widget.width!,
          obstacles: widget.obstacles,
        ),
      );
    }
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
      style: style,
      decoration: const InputDecoration(
        border: InputBorder.none,
        hintText: 'Pište nebo diktujte…',
        isCollapsed: true,
        contentPadding: EdgeInsets.symmetric(vertical: 8),
      ),
    );
  }
}
