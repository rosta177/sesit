import 'formula.dart';

/// Druh čísla v buňce.
enum NumberKind { general, number, currency, percent, date }

/// Zarovnání textu v buňce.
enum CellAlign { auto, left, center, right }

/// Formát buňky tabulky. V datech bloku je pod klíčem `fmt` jako mapa
/// adresa → JSON tohoto formátu; výchozí formát se neukládá.
class CellFormat {
  const CellFormat({
    this.kind = NumberKind.general,
    this.decimals,
    this.bold = false,
    this.align = CellAlign.auto,
    this.color,
    this.fill,
  });

  final NumberKind kind;

  /// Počet desetinných míst; `null` = podle druhu (měna 2, jinak jak vyjde).
  final int? decimals;
  final bool bold;
  final CellAlign align;

  /// Barva textu a výplně jako ARGB, `null` = výchozí.
  final int? color;
  final int? fill;

  bool get isDefault =>
      kind == NumberKind.general &&
      decimals == null &&
      !bold &&
      align == CellAlign.auto &&
      color == null &&
      fill == null;

  CellFormat copyWith({
    NumberKind? kind,
    int? Function()? decimals,
    bool? bold,
    CellAlign? align,
    int? Function()? color,
    int? Function()? fill,
  }) => CellFormat(
    kind: kind ?? this.kind,
    decimals: decimals == null ? this.decimals : decimals(),
    bold: bold ?? this.bold,
    align: align ?? this.align,
    color: color == null ? this.color : color(),
    fill: fill == null ? this.fill : fill(),
  );

  Map<String, Object?> toJson() => {
    if (kind != NumberKind.general) 'k': kind.name,
    'd': ?decimals,
    if (bold) 'b': true,
    if (align != CellAlign.auto) 'a': align.name,
    'c': ?color,
    'f': ?fill,
  };

  factory CellFormat.fromJson(Map<String, Object?> j) => CellFormat(
    kind: NumberKind.values.asNameMap()[j['k']] ?? NumberKind.general,
    decimals: (j['d'] as num?)?.toInt(),
    bold: j['b'] == true,
    align: CellAlign.values.asNameMap()[j['a']] ?? CellAlign.auto,
    color: (j['c'] as num?)?.toInt(),
    fill: (j['f'] as num?)?.toInt(),
  );

  /// Text, jak se hodnota v buňce ukáže.
  String display(CellValue v) {
    if (v is! NumberValue) return v.display;
    final x = v.value;
    switch (kind) {
      case NumberKind.general:
        return decimals == null || v.isDate
            ? v.display
            : _fixed(x, decimals!, false);
      case NumberKind.number:
        return _fixed(x, decimals ?? 0, true);
      case NumberKind.currency:
        return '${_fixed(x, decimals ?? 2, true)} Kč';
      case NumberKind.percent:
        return '${_fixed(x * 100, decimals ?? 0, true)} %';
      case NumberKind.date:
        return formatDate(x);
    }
  }
}

/// Číslo s pevným počtem desetinných míst, desetinnou čárkou a případně
/// mezerou mezi tisíci (česky).
String _fixed(double x, int decimals, bool thousands) {
  if (x.isNaN || x.isInfinite) return '#ČÍSLO';
  final s = x.abs().toStringAsFixed(decimals.clamp(0, 10));
  final parts = s.split('.');
  var whole = parts[0];
  if (thousands && whole.length > 3) {
    final b = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) b.write('\u00a0');
      b.write(whole[i]);
    }
    whole = b.toString();
  }
  final sign = x < 0 && s.replaceAll(RegExp('[0.]'), '').isNotEmpty ? '-' : '';
  return parts.length > 1 ? '$sign$whole,${parts[1]}' : '$sign$whole';
}
