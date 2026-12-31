/// Malý vyhodnocovač vzorců pro tabulky a formuláře (architektura kap. 12).
///
/// Umí čísla (s desetinnou čárkou i tečkou), `+ - * /`, závorky, odkazy na
/// buňky (`A1`) a rozsahy (`A1:B3`) a funkce SUMA/SUM, PRŮMĚR/AVERAGE, MIN,
/// MAX, POČET/COUNT. Argumenty se oddělují středníkem nebo čárkou.
/// Cyklické odkazy vrací chybu `#CYKLUS`.
library;

/// Výsledek buňky: číslo, text, nebo chyba.
sealed class CellValue {
  const CellValue();

  /// Text pro zobrazení v buňce.
  String get display;
}

class NumberValue extends CellValue {
  const NumberValue(this.value, {this.isDate = false});
  final double value;

  /// Zadané jako datum (číslo je počet dní jako v Excelu).
  final bool isDate;

  @override
  String get display => isDate ? formatDate(value) : formatNumber(value);
}

/// Datum jako pořadové číslo dne, stejně jako Excel (1. 1. 1900 = 1).
double dateToSerial(DateTime d) => DateTime.utc(
  d.year,
  d.month,
  d.day,
).difference(DateTime.utc(1899, 12, 30)).inDays.toDouble();

DateTime serialToDate(double serial) =>
    DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));

/// Datum česky: 27. 12. 2026.
String formatDate(double serial) {
  if (serial.isNaN || serial.isInfinite) return '#ČÍSLO';
  final d = serialToDate(serial);
  return '${d.day}. ${d.month}. ${d.year}';
}

final _dateRe = RegExp(r'^(\d{1,2})\.\s*(\d{1,2})\.\s*(\d{4})$');

/// Přečte datum ve tvaru `27.12.2026` nebo `27. 12. 2026`.
double? parseDate(String s) {
  final m = _dateRe.firstMatch(s.trim());
  if (m == null) return null;
  final day = int.parse(m[1]!), month = int.parse(m[2]!);
  final year = int.parse(m[3]!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final d = DateTime.utc(year, month, day);
  if (d.month != month) return null; // 31. 2.
  return dateToSerial(d);
}

class TextValue extends CellValue {
  const TextValue(this.value);
  final String value;

  @override
  String get display => value;
}

class ErrorValue extends CellValue {
  const ErrorValue(this.code);
  final String code;

  @override
  String get display => code;
}

/// Číslo v české podobě: desetinná čárka, bez zbytečných nul.
String formatNumber(double v) {
  if (v.isNaN || v.isInfinite) return '#ČÍSLO';
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
  var s = v.toStringAsFixed(10);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s.replaceAll('.', ',');
}

/// Název sloupce podle indexu od 0: A, B, … Z, AA, AB…
String columnName(int index) {
  var n = index + 1;
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

/// Adresa buňky, např. `B3` pro sloupec 1 a řádek 2 (od 0).
String cellAddress(int col, int row) => '${columnName(col)}${row + 1}';

final _addr = RegExp(r'^([A-Z]+)([0-9]+)$');

/// Rozloží adresu `B3` na (sloupec, řádek) od 0, nebo `null`.
(int, int)? parseAddress(String a) {
  final m = _addr.firstMatch(a.toUpperCase());
  if (m == null) return null;
  var col = 0;
  for (final c in m.group(1)!.codeUnits) {
    col = col * 26 + (c - 64);
  }
  return (col - 1, int.parse(m.group(2)!) - 1);
}

class _FormulaError implements Exception {
  const _FormulaError(this.code);
  final String code;
}

/// Vyhodnotí všechny buňky tabulky. [raw] mapuje adresu (`A1`) na obsah,
/// jak ho uživatel napsal; vzorec začíná `=`.
class Sheet {
  Sheet(this.raw);

  final Map<String, String> raw;
  final Map<String, CellValue> _cache = {};
  final Set<String> _evaluating = {};

  CellValue valueOf(String address) {
    final a = address.toUpperCase();
    final cached = _cache[a];
    if (cached != null) return cached;
    if (_evaluating.contains(a)) throw const _FormulaError('#CYKLUS');
    _evaluating.add(a);
    CellValue v;
    try {
      v = _evaluate(raw[a] ?? '');
    } on _FormulaError catch (e) {
      // Buňka ve smyčce dostane chybu, ostatní buňky se dál počítají.
      v = ErrorValue(e.code);
    } finally {
      _evaluating.remove(a);
    }
    _cache[a] = v;
    return v;
  }

  CellValue _evaluate(String text) {
    final t = text.trim();
    if (t.isEmpty) return const TextValue('');
    if (!t.startsWith('=')) {
      final n = parseNumber(t);
      if (n != null) return NumberValue(n);
      final d = parseDate(t);
      return d == null ? TextValue(text) : NumberValue(d, isDate: true);
    }
    // `$` jen ukotvuje adresu při kopírování, pro výpočet nehraje roli.
    final p = _Parser(t.substring(1).replaceAll(r'$', ''), this);
    final v = p.parse();
    if (v is _Num) return NumberValue(v.value);
    if (v is _Text) return TextValue(v.value);
    throw const _FormulaError('#HODNOTA');
  }
}

/// Číslo z textu: `1 234,5`, `1234.5`, `-3`. Jinak `null`.
double? parseNumber(String s) {
  final t = s.trim().replaceAll(RegExp(r'[\s\u00A0]'), '');
  if (!RegExp(r'^[-+]?(\d+([.,]\d*)?|[.,]\d+)$').hasMatch(t)) return null;
  return double.tryParse(t.replaceAll(',', '.'));
}

// ------------------------------------------------------------ parser

sealed class _Val {}

class _Num extends _Val {
  _Num(this.value);
  final double value;
}

class _Text extends _Val {
  _Text(this.value);
  final String value;
}

class _Range extends _Val {
  _Range(this.cells);
  final List<String> cells;
}

class _Parser {
  _Parser(this.src, this.sheet);

  final String src;
  final Sheet sheet;
  int pos = 0;

  _Val parse() {
    final v = _expr();
    _skip();
    if (pos < src.length) throw const _FormulaError('#SYNTAXE');
    return v;
  }

  void _skip() {
    while (pos < src.length && src[pos] == ' ') {
      pos++;
    }
  }

  bool _eat(String c) {
    _skip();
    if (pos < src.length && src[pos] == c) {
      pos++;
      return true;
    }
    return false;
  }

  double _num(_Val v) {
    switch (v) {
      case _Num(:final value):
        return value;
      case _Text(:final value):
        if (value.isEmpty) return 0;
        throw const _FormulaError('#HODNOTA');
      case _Range(:final cells):
        if (cells.length == 1) return _num(_cell(cells.single));
        throw const _FormulaError('#HODNOTA');
    }
  }

  _Val _cell(String a) {
    final v = sheet.valueOf(a);
    return switch (v) {
      NumberValue(:final value) => _Num(value),
      TextValue(:final value) => _Text(value),
      ErrorValue(:final code) => throw _FormulaError(code),
    };
  }

  _Val _expr() {
    var left = _term();
    while (true) {
      if (_eat('+')) {
        left = _Num(_num(left) + _num(_term()));
      } else if (_eat('-')) {
        left = _Num(_num(left) - _num(_term()));
      } else {
        return left;
      }
    }
  }

  _Val _term() {
    var left = _unary();
    while (true) {
      if (_eat('*')) {
        left = _Num(_num(left) * _num(_unary()));
      } else if (_eat('/')) {
        final d = _num(_unary());
        if (d == 0) throw const _FormulaError('#DĚLENÍ_0');
        left = _Num(_num(left) / d);
      } else {
        return left;
      }
    }
  }

  _Val _unary() {
    if (_eat('-')) return _Num(-_num(_unary()));
    if (_eat('+')) return _unary();
    return _primary();
  }

  _Val _primary() {
    _skip();
    if (_eat('(')) {
      final v = _expr();
      if (!_eat(')')) throw const _FormulaError('#SYNTAXE');
      return v;
    }
    final numMatch = RegExp(r'\d+([.,]\d+)?|[.,]\d+').matchAsPrefix(src, pos);
    if (numMatch != null) {
      // Čárka je číslo jen s číslicí hned za ní, jinak odděluje argumenty.
      pos = numMatch.end;
      return _Num(double.parse(numMatch.group(0)!.replaceAll(',', '.')));
    }
    final word = RegExp(r'[A-Za-zÁ-žÀ-ÿ]+[0-9]*').matchAsPrefix(src, pos);
    if (word == null) throw const _FormulaError('#SYNTAXE');
    pos = word.end;
    final name = word.group(0)!.toUpperCase();
    if (_eat('(')) return _function(name);
    final a = parseAddress(name);
    if (a == null) throw const _FormulaError('#NÁZEV');
    if (_eat(':')) {
      _skip();
      final w2 = RegExp(r'[A-Za-z]+[0-9]+').matchAsPrefix(src, pos);
      final b = w2 == null ? null : parseAddress(w2.group(0)!);
      if (b == null) throw const _FormulaError('#SYNTAXE');
      pos = w2!.end;
      final cells = <String>[];
      final (c1, r1) = a;
      final (c2, r2) = b;
      for (var r = r1 < r2 ? r1 : r2; r <= (r1 < r2 ? r2 : r1); r++) {
        for (var c = c1 < c2 ? c1 : c2; c <= (c1 < c2 ? c2 : c1); c++) {
          cells.add(cellAddress(c, r));
        }
      }
      return _Range(cells);
    }
    return _cell(name);
  }

  _Val _function(String name) {
    final args = <_Val>[];
    if (!_eat(')')) {
      do {
        args.add(_expr());
      } while (_eat(';') || _eat(','));
      if (!_eat(')')) throw const _FormulaError('#SYNTAXE');
    }
    // Čísla ze všech argumentů; text a prázdné buňky v rozsahu se přeskočí.
    final nums = <double>[];
    for (final a in args) {
      if (a is _Range) {
        for (final c in a.cells) {
          final v = _cell(c);
          if (v is _Num) nums.add(v.value);
        }
      } else {
        nums.add(_num(a));
      }
    }
    switch (_normalizeName(name)) {
      case 'SUM':
        return _Num(nums.fold(0.0, (a, b) => a + b));
      case 'AVERAGE':
        if (nums.isEmpty) throw const _FormulaError('#DĚLENÍ_0');
        return _Num(nums.fold(0.0, (a, b) => a + b) / nums.length);
      case 'MIN':
        return _Num(nums.isEmpty ? 0 : nums.reduce((a, b) => a < b ? a : b));
      case 'MAX':
        return _Num(nums.isEmpty ? 0 : nums.reduce((a, b) => a > b ? a : b));
      case 'COUNT':
        return _Num(nums.length.toDouble());
      default:
        throw const _FormulaError('#NÁZEV');
    }
  }

  static String _normalizeName(String n) => switch (n) {
    'SUM' || 'SUMA' => 'SUM',
    'AVERAGE' || 'PRŮMĚR' || 'PRUMER' => 'AVERAGE',
    'MIN' => 'MIN',
    'MAX' => 'MAX',
    'COUNT' || 'POČET' || 'POCET' => 'COUNT',
    _ => n,
  };
}

/// Rozpozná tabulku ve vloženém textu: řádky oddělené koncem řádku,
/// buňky tabulátorem (Excel, Google Tabulky), jinak středníkem nebo čárkou
/// (CSV). Uvozovky podle CSV. Vrací `null`, když nejde o tabulku.
List<List<String>>? parseTable(String text) {
  final t = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trimRight();
  if (t.isEmpty) return null;
  // Oddělovač: tabulátor (Excel, Google Tabulky), jinak středník nebo
  // čárka, ale jen když je na všech řádcích stejně (CSV). Obyčejný text
  // s čárkami se vloží jako jeden sloupec, řádek pod řádek.
  final lines = t.split('\n').where((l) => l.trim().isNotEmpty).toList();
  int countOutsideQuotes(String l, String sep) {
    var n = 0;
    var quoted = false;
    for (var i = 0; i < l.length; i++) {
      if (l[i] == '"') quoted = !quoted;
      if (!quoted && l[i] == sep) n++;
    }
    return n;
  }

  bool consistent(String sep) {
    final counts = lines.map((l) => countOutsideQuotes(l, sep)).toSet();
    return counts.length == 1 && counts.first > 0;
  }

  final String sep;
  if (t.contains('\t')) {
    sep = '\t';
  } else if (consistent(';')) {
    sep = ';';
  } else if (consistent(',')) {
    sep = ',';
  } else {
    return [
      for (final l in t.split('\n')) [l],
    ];
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < t.length && t[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"' && cell.isEmpty) {
      quoted = true;
    } else if (c == sep) {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n') {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString());
  rows.add(row);
  if (rows.length < 2 && rows.first.length < 2) return null;
  final width = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
  return [
    for (final r in rows) [...r, for (var i = r.length; i < width; i++) ''],
  ];
}

/// Přečísluje buňky po vložení nebo smazání řádku či sloupce.
///
/// [col] nebo [row] je index, kde se vkládá (`delta` = 1) nebo maže
/// (`delta` = -1). Odkazy uvnitř vzorců se zatím neposouvají.
Map<String, T> shiftCells<T>(
  Map<String, T> cells, {
  int? col,
  int? row,
  required int delta,
}) {
  final out = <String, T>{};
  cells.forEach((addr, value) {
    final p = parseAddress(addr);
    if (p == null) return;
    var (c, r) = p;
    if (col != null) {
      if (delta < 0 && c == col) return;
      if (c >= col) c += delta;
    }
    if (row != null) {
      if (delta < 0 && r == row) return;
      if (r >= row) r += delta;
    }
    out[cellAddress(c, r)] = value;
  });
  return out;
}

final _ref = RegExp(r'(\$?)([A-Za-z]{1,3})(\$?)([0-9]+)(?![A-Za-z0-9(])');

/// Posune adresy ve vzorci o [dCol] sloupců a [dRow] řádků, jako při
/// kopírování buňky v tabulkových aplikacích. Adresa se `$` (např. `$A$1`,
/// `A$1`) zůstane v ukotvené části stejná. Text, který není vzorec, se
/// vrátí beze změny. Adresa mimo tabulku (před A1) se změní na `#ODKAZ`.
String shiftFormula(String raw, int dCol, int dRow) {
  if (!raw.trimLeft().startsWith('=')) return raw;
  return raw.replaceAllMapped(_ref, (m) {
    // Názvy funkcí (SUMA, PRŮMĚR) mají za sebou závorku, ne číslici, takže
    // je regulární výraz nezachytí; slovo s číslicí uprostřed jména taky ne.
    final start = m.start;
    if (start > 0 && RegExp(r'[A-Za-zÁ-žÀ-ÿ0-9]').hasMatch(raw[start - 1])) {
      return m.group(0)!;
    }
    final p = parseAddress('${m.group(2)}${m.group(4)}');
    if (p == null) return m.group(0)!;
    var (c, r) = p;
    if (m.group(1)!.isEmpty) c += dCol;
    if (m.group(3)!.isEmpty) r += dRow;
    if (c < 0 || r < 0) return '#ODKAZ';
    final name = columnName(c);
    return '${m.group(1)}$name${m.group(3)}${r + 1}';
  });
}
