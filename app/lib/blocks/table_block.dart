import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Blok tabulky: buňky s textem, čísly a vzorci (začínají `=`).
///
/// Data bloku: `rows`, `cols` a `cells` (adresa → obsah, jak ho uživatel
/// napsal). Vypočtené hodnoty se neukládají, počítají se při zobrazení.
class TableBlockView extends StatefulWidget {
  const TableBlockView({
    super.key,
    required this.block,
    required this.onChanged,
    this.paperColor = Colors.white,
  });

  final Block block;
  final void Function(Map<String, Object?> data) onChanged;

  /// Barva papíru, kterou tabulka zakryje řádkování pod sebou.
  final Color paperColor;

  /// Krytí pozadí tabulky (0 = průhledné, 1 = zakryje papír), v datech `bg`.
  static double opacityOf(Block b) =>
      ((b.data['bg'] as num?)?.toDouble() ?? 1).clamp(0.0, 1.0);

  /// Velikost tabulky (bez měřítka stránky), i s tlačítky pod ní.
  static Size sizeOf(Block b) {
    final rows = (b.data['rows'] as num?)?.toInt() ?? 3;
    final cols = (b.data['cols'] as num?)?.toInt() ?? 3;
    return Size(
      headerSize + cols * cellWidth,
      headerSize * 0.75 + rows * cellHeight + 40,
    );
  }

  static const double cellWidth = 110;
  static const double cellHeight = 40;
  static const double headerSize = 36;

  /// Data nové prázdné tabulky.
  static Map<String, Object?> emptyData({int rows = 3, int cols = 3}) => {
    'rows': rows,
    'cols': cols,
    'cells': <String, String>{},
  };

  @override
  State<TableBlockView> createState() => _TableBlockViewState();
}

class _TableBlockViewState extends State<TableBlockView> {
  late int _rows;
  late int _cols;
  late Map<String, String> _cells;
  late Sheet _sheet;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TableBlockView old) {
    super.didUpdateWidget(old);
    if (old.block.data != widget.block.data) _load();
  }

  void _load() {
    final d = widget.block.data;
    _rows = (d['rows'] as num?)?.toInt() ?? 3;
    _cols = (d['cols'] as num?)?.toInt() ?? 3;
    _cells = {
      for (final e in ((d['cells'] as Map?) ?? const {}).entries)
        e.key as String: e.value as String,
    };
    _sheet = Sheet(_cells);
  }

  void _commit() {
    _sheet = Sheet(_cells);
    setState(() {});
    widget.onChanged({
      ...widget.block.data,
      'rows': _rows,
      'cols': _cols,
      'cells': Map<String, String>.of(_cells),
    });
  }

  void _setCell(String addr, String value) {
    if ((_cells[addr] ?? '') == value) return;
    if (value.isEmpty) {
      _cells.remove(addr);
    } else {
      _cells[addr] = value;
    }
    _commit();
  }

  void _insertCol(int at) {
    _cells = shiftCells(_cells, col: at, delta: 1);
    _cols++;
    _commit();
  }

  void _deleteCol(int at) {
    if (_cols <= 1) return;
    _cells = shiftCells(_cells, col: at, delta: -1);
    _cols--;
    _commit();
  }

  void _insertRow(int at) {
    _cells = shiftCells(_cells, row: at, delta: 1);
    _rows++;
    _commit();
  }

  void _deleteRow(int at) {
    if (_rows <= 1) return;
    _cells = shiftCells(_cells, row: at, delta: -1);
    _rows--;
    _commit();
  }

  /// Vloží tabulku ze schránky (Excel, Google Tabulky, CSV) od buňky A1.
  /// Přenášejí se hodnoty, vzorce z původní aplikace ne.
  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final table = data?.text == null ? null : parseTable(data!.text!);
    if (!mounted) return;
    if (table == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ve schránce není tabulka.')),
      );
      return;
    }
    _cells = {};
    for (var r = 0; r < table.length; r++) {
      for (var c = 0; c < table[r].length; c++) {
        final v = table[r][c].trim();
        if (v.isNotEmpty) _cells[cellAddress(c, r)] = v;
      }
    }
    _rows = table.length;
    _cols = table.first.length;
    _commit();
  }

  @override
  Widget build(BuildContext context) {
    const w = TableBlockView.cellWidth, h = TableBlockView.cellHeight;
    const hs = TableBlockView.headerSize;
    final border = BorderSide(color: Colors.black.withValues(alpha: 0.15));
    final headerStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Colors.black54);

    Widget header(
      String text,
      double width,
      double height,
      List<PopupMenuEntry<String>> items,
      void Function(String) onSel,
    ) => PopupMenuButton<String>(
      tooltip: '',
      onSelected: onSel,
      itemBuilder: (_) => items,
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.04),
          border: Border(right: border, bottom: border),
        ),
        child: Text(text, style: headerStyle),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            decoration: BoxDecoration(
              color: widget.paperColor.withValues(
                alpha: TableBlockView.opacityOf(widget.block),
              ),
              border: Border(top: border, left: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: hs,
                      height: hs * 0.75,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.04),
                        border: Border(right: border, bottom: border),
                      ),
                    ),
                    for (var c = 0; c < _cols; c++)
                      header(
                        columnName(c),
                        w,
                        hs * 0.75,
                        const [
                          PopupMenuItem(
                            value: 'left',
                            child: Text('Vložit sloupec vlevo'),
                          ),
                          PopupMenuItem(
                            value: 'right',
                            child: Text('Vložit sloupec vpravo'),
                          ),
                          PopupMenuItem(
                            value: 'del',
                            child: Text('Smazat sloupec'),
                          ),
                        ],
                        (v) => switch (v) {
                          'left' => _insertCol(c),
                          'right' => _insertCol(c + 1),
                          _ => _deleteCol(c),
                        },
                      ),
                  ],
                ),
                for (var r = 0; r < _rows; r++)
                  Row(
                    children: [
                      header(
                        '${r + 1}',
                        hs,
                        h,
                        const [
                          PopupMenuItem(
                            value: 'above',
                            child: Text('Vložit řádek nad'),
                          ),
                          PopupMenuItem(
                            value: 'below',
                            child: Text('Vložit řádek pod'),
                          ),
                          PopupMenuItem(
                            value: 'del',
                            child: Text('Smazat řádek'),
                          ),
                        ],
                        (v) => switch (v) {
                          'above' => _insertRow(r),
                          'below' => _insertRow(r + 1),
                          _ => _deleteRow(r),
                        },
                      ),
                      for (var c = 0; c < _cols; c++)
                        _TableCell(
                          key: ValueKey('${cellAddress(c, r)}:$_rows:$_cols'),
                          raw: _cells[cellAddress(c, r)] ?? '',
                          value: _sheet.valueOf(cellAddress(c, r)),
                          border: border,
                          onCommit: (v) => _setCell(cellAddress(c, r), v),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: () => _insertRow(_rows),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Řádek'),
            ),
            TextButton.icon(
              onPressed: () => _insertCol(_cols),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Sloupec'),
            ),
            TextButton.icon(
              onPressed: _paste,
              icon: const Icon(Icons.content_paste, size: 18),
              label: const Text('Vložit ze schránky'),
            ),
            PopupMenuButton<double>(
              tooltip: 'Pozadí tabulky',
              initialValue: TableBlockView.opacityOf(widget.block),
              onSelected: (v) =>
                  widget.onChanged({...widget.block.data, 'bg': v}),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 1.0, child: Text('Pozadí zakryje papír')),
                PopupMenuItem(value: 0.7, child: Text('Pozadí 70 %')),
                PopupMenuItem(value: 0.4, child: Text('Pozadí 40 %')),
                PopupMenuItem(value: 0.0, child: Text('Průhledné pozadí')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.opacity,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Pozadí',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Buňka: při úpravě ukazuje, co uživatel napsal (i vzorec), jinak výsledek.
class _TableCell extends StatefulWidget {
  const _TableCell({
    super.key,
    required this.raw,
    required this.value,
    required this.border,
    required this.onCommit,
  });

  final String raw;
  final CellValue value;
  final BorderSide border;
  final void Function(String value) onCommit;

  @override
  State<_TableCell> createState() => _TableCellState();
}

class _TableCellState extends State<_TableCell> {
  late final _controller = TextEditingController(text: widget.raw);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _controller.text = widget.raw;
        _controller.selection = TextSelection.collapsed(
          offset: _controller.text.length,
        );
      } else {
        widget.onCommit(_controller.text);
      }
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(_TableCell old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _controller.text = widget.raw;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final editing = _focus.hasFocus;
    final isNumber = v is NumberValue;
    final isError = v is ErrorValue;
    final isFormula = widget.raw.trim().startsWith('=');
    return Container(
      width: TableBlockView.cellWidth,
      height: TableBlockView.cellHeight,
      decoration: BoxDecoration(
        color: editing
            ? const Color(0x141E88E5)
            : isFormula
            ? const Color(0x0A43A047)
            : null,
        border: Border(right: widget.border, bottom: widget.border),
      ),
      child: Stack(
        children: [
          // Výsledek je vidět, když se buňka neupravuje.
          if (!editing)
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Align(
                    alignment: isNumber
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Text(
                      v.display,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isError ? Colors.red.shade700 : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Opacity(
            opacity: editing ? 1 : 0,
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              stylusHandwritingEnabled: false,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _focus.unfocus(),
              onTapOutside: (_) => _focus.unfocus(),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 11,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
