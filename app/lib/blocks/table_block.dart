import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cell_format_sheet.dart';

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

  /// Ukazovat písmena sloupců a čísla řádků? V datech `hdr`.
  static bool headersOf(Block b) => b.data['hdr'] != false;

  /// Velikost tabulky (bez měřítka stránky), i s tlačítky pod ní.
  static Size sizeOf(Block b) {
    final rows = (b.data['rows'] as num?)?.toInt() ?? 3;
    final cols = (b.data['cols'] as num?)?.toInt() ?? 3;
    final hs = headersOf(b) ? headerSize : 0.0;
    return Size(hs + cols * cellWidth, hs * 0.75 + rows * cellHeight + 40);
  }

  /// Buňka, do které se právě píše: (id bloku, sloupec, řádek). Stránka
  /// podle ní nechá na úchytu pro kopírování prst i pero, ne kreslení.
  static final activeCell = ValueNotifier<(String, int, int)?>(null);

  /// Úchyt pro kopírování v rohu buňky [col], [row] v jednotkách tabulky.
  static Rect fillHandleRect(Block b, int col, int row) {
    final hs = headersOf(b) ? headerSize : 0.0;
    return Rect.fromLTRB(
      hs + (col + 1) * cellWidth - 28,
      hs * 0.75 + (row + 1) * cellHeight - 28,
      hs + (col + 1) * cellWidth,
      hs * 0.75 + (row + 1) * cellHeight,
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
  late Map<String, CellFormat> _fmt;
  late Sheet _sheet;

  /// Klepnutí kamkoli do tabulky neukončí psaní v buňce (kvůli vzorcům).
  final Object _tapGroup = Object();

  /// Buňka, do které se právě píše vzorec. Klepnutí na jinou buňku do něj
  /// vloží její adresu.
  _TableCellState? _formulaEditor;

  /// Cíl kopírování tažením za úchyt: buňky od zdroje po (sloupec, řádek).
  (int, int)? _fillTo;

  /// Zkopíruje obsah a formát buňky [from] do buněk až po [_fillTo],
  /// adresy ve vzorci se posunou.
  void _fill(int c0, int r0, String raw) {
    final to = _fillTo;
    _fillTo = null;
    if (to == null) return setState(() {});
    final (c1, r1) = to;
    final src = cellAddress(c0, r0);
    final fmt = _fmt[src];
    if (raw.isEmpty) {
      _cells.remove(src);
    } else {
      _cells[src] = raw;
    }
    for (var r = r0 < r1 ? r0 : r1; r <= (r0 < r1 ? r1 : r0); r++) {
      for (var c = c0 < c1 ? c0 : c1; c <= (c0 < c1 ? c1 : c0); c++) {
        if (c == c0 && r == r0) continue;
        final a = cellAddress(c, r);
        final v = shiftFormula(raw, c - c0, r - r0);
        if (v.isEmpty) {
          _cells.remove(a);
        } else {
          _cells[a] = v;
        }
        if (fmt != null) _fmt[a] = fmt;
      }
    }
    _commit();
  }

  bool _inFill(int c, int r, int c0, int r0) {
    final to = _fillTo;
    if (to == null) return false;
    final (c1, r1) = to;
    return (c - c0) * (c - c1) <= 0 && (r - r0) * (r - r1) <= 0;
  }

  (int, int)? _fillSource;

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
    _fmt = {
      for (final e in ((d['fmt'] as Map?) ?? const {}).entries)
        e.key as String: CellFormat.fromJson(
          (e.value as Map).cast<String, Object?>(),
        ),
    };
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
      'fmt': {
        for (final e in _fmt.entries)
          if (!e.value.isDefault) e.key: e.value.toJson(),
      },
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

  /// Formát vybraných buněk; změny se projeví hned.
  Future<void> _editFormat(List<String> addrs, String title) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => CellFormatSheet(
        title: title,
        initial: _fmt[addrs.first] ?? const CellFormat(),
        onChanged: (f) {
          for (final a in addrs) {
            _fmt[a] = f;
          }
          _commit();
        },
      ),
    );
  }

  void _showFormulaHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vzorce v tabulce'),
        content: const SingleChildScrollView(
          child: Text(
            'Vzorec začíná rovnítkem, třeba =A1+B1 nebo =A1*2.\n\n'
            'Funkce:\n'
            '=SUMA(A1:A5) součet\n'
            '=PRŮMĚR(A1:A5) průměr\n'
            '=MIN(A1:A5), =MAX(A1:A5)\n'
            '=POČET(A1:A5) počet čísel\n\n'
            'Oddělovač je středník, desetinná čárka jako v Excelu. '
            'Fungují i anglické názvy (SUM, AVERAGE, COUNT).\n\n'
            'Datum pište jako 27.12.2026, počítat s ním jde: '
            '=A1+7 je o týden později (formát Datum).\n\n'
            'Formát čísla, tučné písmo, zarovnání a barvu nastavíte '
            'dlouhým podržením buňky, pro celý sloupec v nabídce jeho '
            'písmene.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Rozumím'),
          ),
        ],
      ),
    );
  }

  void _insertCol(int at) {
    _cells = shiftCells(_cells, col: at, delta: 1);
    _fmt = shiftCells(_fmt, col: at, delta: 1);
    _cols++;
    _commit();
  }

  void _deleteCol(int at) {
    if (_cols <= 1) return;
    _cells = shiftCells(_cells, col: at, delta: -1);
    _fmt = shiftCells(_fmt, col: at, delta: -1);
    _cols--;
    _commit();
  }

  void _insertRow(int at) {
    _cells = shiftCells(_cells, row: at, delta: 1);
    _fmt = shiftCells(_fmt, row: at, delta: 1);
    _rows++;
    _commit();
  }

  void _deleteRow(int at) {
    if (_rows <= 1) return;
    _cells = shiftCells(_cells, row: at, delta: -1);
    _fmt = shiftCells(_fmt, row: at, delta: -1);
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
    final rows = table.length;
    final cols = table.fold(1, (m, r) => r.length > m ? r.length : m);
    if (rows > 50 || cols > 12) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Vložit velkou tabulku?'),
          content: Text(
            'Ve schránce je $rows řádků a $cols sloupců. '
            'Tabulka bude na stránce hodně velká.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Zrušit'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Vložit'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final before = Map<String, Object?>.of(widget.block.data);
    _cells = {};
    _fmt = {};
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < table[r].length; c++) {
        final v = table[r][c].trim();
        if (v.isNotEmpty) _cells[cellAddress(c, r)] = v;
      }
    }
    _rows = rows;
    _cols = cols;
    _commit();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Vloženo $rows × $cols.'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Vrátit',
          onPressed: () => widget.onChanged(before),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const w = TableBlockView.cellWidth, h = TableBlockView.cellHeight;
    const hs = TableBlockView.headerSize;
    final showHeaders = TableBlockView.headersOf(widget.block);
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
                if (showHeaders)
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
                            PopupMenuItem(
                              value: 'fmt',
                              child: Text('Formát sloupce…'),
                            ),
                          ],
                          (v) => switch (v) {
                            'left' => _insertCol(c),
                            'right' => _insertCol(c + 1),
                            'fmt' => _editFormat([
                              for (var r = 0; r < _rows; r++) cellAddress(c, r),
                            ], 'Formát sloupce ${columnName(c)}'),
                            _ => _deleteCol(c),
                          },
                        ),
                    ],
                  ),
                for (var r = 0; r < _rows; r++)
                  Row(
                    children: [
                      if (showHeaders)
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
                          format: _fmt[cellAddress(c, r)] ?? const CellFormat(),
                          address: cellAddress(c, r),
                          col: c,
                          row: r,
                          inFill:
                              _fillSource != null &&
                              _inFill(c, r, _fillSource!.$1, _fillSource!.$2),
                          tapGroup: _tapGroup,
                          table: this,
                          onCommit: (v) => _setCell(cellAddress(c, r), v),
                          onFormat: () => _editFormat([
                            cellAddress(c, r),
                          ], 'Formát buňky ${cellAddress(c, r)}'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        // Všechny akce tabulky v jednom rozbalovacím tlačítku, aby lišta
        // nezabírala místo na stránce.
        PopupMenuButton<String>(
          tooltip: 'Akce tabulky',
          onSelected: (v) {
            switch (v) {
              case 'row':
                _insertRow(_rows);
              case 'col':
                _insertCol(_cols);
              case 'paste':
                _paste();
              case 'hdr':
                widget.onChanged({...widget.block.data, 'hdr': !showHeaders});
              case 'fx':
                _showFormulaHelp();
              default:
                if (v.startsWith('bg:')) {
                  widget.onChanged({
                    ...widget.block.data,
                    'bg': double.parse(v.substring(3)),
                  });
                }
            }
          },
          itemBuilder: (_) {
            final bg = TableBlockView.opacityOf(widget.block);
            PopupMenuItem<String> item(String v, IconData icon, String t) =>
                PopupMenuItem(
                  value: v,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(icon),
                    title: Text(t),
                  ),
                );
            PopupMenuItem<String> bgItem(double v, String t) => item(
              'bg:$v',
              bg == v ? Icons.radio_button_checked : Icons.radio_button_off,
              t,
            );
            return [
              item('row', Icons.table_rows_outlined, 'Přidat řádek'),
              item('col', Icons.view_column_outlined, 'Přidat sloupec'),
              item('paste', Icons.content_paste, 'Vložit ze schránky'),
              item(
                'hdr',
                showHeaders ? Icons.grid_off : Icons.grid_on,
                showHeaders
                    ? 'Skrýt názvy sloupců a čísla řádků'
                    : 'Ukázat názvy sloupců a čísla řádků',
              ),
              item('fx', Icons.functions, 'Vzorce: nápověda'),
              const PopupMenuDivider(),
              bgItem(1.0, 'Pozadí zakryje papír'),
              bgItem(0.7, 'Pozadí 70 %'),
              bgItem(0.4, 'Pozadí 40 %'),
              bgItem(0.0, 'Průhledné pozadí'),
            ];
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Možnosti',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                Icon(
                  Icons.arrow_drop_down,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Buňka: při úpravě ukazuje, co uživatel napsal (i vzorec), jinak výsledek.
class _TableCell extends StatefulWidget {
  const _TableCell({
    super.key,
    required this.address,
    required this.col,
    required this.row,
    required this.inFill,
    required this.tapGroup,
    required this.table,
    required this.raw,
    required this.value,
    required this.border,
    required this.onCommit,
    required this.format,
    required this.onFormat,
  });

  final String address;
  final int col;
  final int row;
  final bool inFill;
  final Object tapGroup;
  final _TableBlockViewState table;
  final String raw;
  final CellValue value;
  final BorderSide border;
  final void Function(String value) onCommit;
  final CellFormat format;
  final VoidCallback onFormat;

  @override
  State<_TableCell> createState() => _TableCellState();
}

class _TableCellState extends State<_TableCell> {
  late final _controller = TextEditingController(text: widget.raw);
  final _focus = FocusNode();

  /// Pole pro psaní se vytvoří jen u upravované buňky; velká tabulka by
  /// se stovkami polí zpomalila celou stránku i psaní perem.
  bool _editing = false;

  /// Úsek textu s naposledy klepnutou adresou; další klepnutí ji nahradí.
  TextRange? _lastRef;

  /// Obsah už uložilo kopírování tažením.
  bool _skipCommit = false;

  bool get _isFormula => _controller.text.trimLeft().startsWith('=');

  /// Vloží adresu buňky na místo kurzoru ve vzorci.
  void insertRef(String addr) {
    final t = _controller.text;
    var sel = _controller.selection;
    if (!sel.isValid) sel = TextSelection.collapsed(offset: t.length);
    var start = sel.start, end = sel.end;
    final last = _lastRef;
    if (last != null && sel.isCollapsed && sel.start == last.end) {
      start = last.start;
    }
    _controller.value = TextEditingValue(
      text: t.replaceRange(start, end, addr),
      selection: TextSelection.collapsed(offset: start + addr.length),
    );
    _lastRef = TextRange(start: start, end: start + addr.length);
  }

  void _onCellTap() {
    final editor = widget.table._formulaEditor;
    if (editor != null &&
        editor != this &&
        editor.mounted &&
        editor._isFormula) {
      editor.insertRef(widget.address);
      return;
    }
    _startEditing();
  }

  void _startEditing() {
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        widget.table._formulaEditor = this;
        TableBlockView.activeCell.value = (
          widget.table.widget.block.id,
          widget.col,
          widget.row,
        );
        _lastRef = null;
        _controller.text = widget.raw;
        _controller.selection = TextSelection.collapsed(
          offset: _controller.text.length,
        );
      } else {
        if (widget.table._formulaEditor == this) {
          widget.table._formulaEditor = null;
        }
        final a = TableBlockView.activeCell.value;
        if (a != null &&
            a.$1 == widget.table.widget.block.id &&
            a.$2 == widget.col &&
            a.$3 == widget.row) {
          TableBlockView.activeCell.value = null;
        }
        if (!_skipCommit) widget.onCommit(_controller.text);
        _skipCommit = false;
        _editing = false;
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
    final editing = _editing || _focus.hasFocus;
    final isNumber = v is NumberValue;
    final isError = v is ErrorValue;
    final isFormula = widget.raw.trim().startsWith('=');
    final f = widget.format;
    final alignment = switch (f.align) {
      CellAlign.left => Alignment.centerLeft,
      CellAlign.center => Alignment.center,
      CellAlign.right => Alignment.centerRight,
      CellAlign.auto => isNumber ? Alignment.centerRight : Alignment.centerLeft,
    };
    return GestureDetector(
      child: Container(
        width: TableBlockView.cellWidth,
        height: TableBlockView.cellHeight,
        decoration: BoxDecoration(
          color: widget.inFill
              ? const Color(0x331E88E5)
              : editing
              ? const Color(0x141E88E5)
              : f.fill != null
              ? Color(f.fill!)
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
                      alignment: alignment,
                      child: Text(
                        f.display(v),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isError
                              ? Colors.red.shade700
                              : f.color != null
                              ? Color(f.color!)
                              : null,
                          fontWeight: f.bold ? FontWeight.bold : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (editing)
              TextField(
                controller: _controller,
                focusNode: _focus,
                stylusHandwritingEnabled: false,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _focus.unfocus(),
                groupId: widget.tapGroup,
                onChanged: (_) => _lastRef = null,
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
            // Úchyt v pravém dolním rohu: tažením zkopíruje buňku dál.
            if (editing)
              Positioned(
                right: 0,
                bottom: 0,
                width: 28,
                height: 28,
                child: TapRegion(
                  groupId: widget.tapGroup,
                  child: GestureDetector(
                    key: const ValueKey('fill-handle'),
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => widget.table.setState(() {
                      widget.table._fillSource = (widget.col, widget.row);
                      widget.table._fillTo = (widget.col, widget.row);
                    }),
                    onPanUpdate: (d) {
                      // Pozice prstu vůči rohu buňky v jednotkách tabulky.
                      final p = d.localPosition - const Offset(28, 28);
                      var dc = (p.dx / TableBlockView.cellWidth).ceil();
                      var dr = (p.dy / TableBlockView.cellHeight).ceil();
                      // Jako v tabulkových aplikacích: jen jedním směrem.
                      if (dc.abs() * TableBlockView.cellWidth >=
                          dr.abs() * TableBlockView.cellHeight) {
                        dr = 0;
                      } else {
                        dc = 0;
                      }
                      final t = widget.table;
                      final to = (
                        (widget.col + dc).clamp(0, t._cols - 1),
                        (widget.row + dr).clamp(0, t._rows - 1),
                      );
                      if (to != t._fillTo) t.setState(() => t._fillTo = to);
                    },
                    onPanEnd: (_) {
                      final t = widget.table;
                      t._fillSource = null;
                      _skipCommit = true;
                      t._fill(widget.col, widget.row, _controller.text);
                      _focus.unfocus();
                    },
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E88E5),
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // Mimo úpravu: klepnutí začne psát, podržení otevře formát.
            if (!editing)
              Positioned.fill(
                child: TapRegion(
                  groupId: widget.tapGroup,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _onCellTap,
                    onLongPress: widget.onFormat,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
