import 'package:core/core.dart';
import 'package:test/test.dart';

String v(Map<String, String> cells, String a) =>
    Sheet(cells).valueOf(a).display;

void main() {
  shiftTests();
  test('adresy a názvy sloupců', () {
    expect(columnName(0), 'A');
    expect(columnName(25), 'Z');
    expect(columnName(26), 'AA');
    expect(parseAddress('AB12'), (27, 11));
    expect(cellAddress(1, 2), 'B3');
  });

  test('čísla s čárkou i tečkou', () {
    expect(parseNumber('1 234,5'), 1234.5);
    expect(parseNumber('3.25'), 3.25);
    expect(parseNumber('abc'), isNull);
    expect(formatNumber(2.5), '2,5');
    expect(formatNumber(4), '4');
  });

  test('aritmetika, priorita a závorky', () {
    expect(v({'A1': '=1+2*3'}, 'A1'), '7');
    expect(v({'A1': '=(1+2)*3'}, 'A1'), '9');
    expect(v({'A1': '=-2+5'}, 'A1'), '3');
    expect(v({'A1': '=7/2'}, 'A1'), '3,5');
    expect(v({'A1': '=1,5*2'}, 'A1'), '3');
  });

  test('odkazy a funkce s rozsahy', () {
    final c = {
      'A1': '10',
      'A2': '20',
      'A3': '30,5',
      'A4': 'text',
      'B1': '=SUMA(A1:A4)',
      'B2': '=PRŮMĚR(A1:A3)',
      'B3': '=max(A1:A3)-MIN(A1;A2)',
      'B4': '=POČET(A1:A4)',
      'B5': '=B1*2',
      'B6': '=SUM(A1,A2,5)',
    };
    expect(v(c, 'B1'), '60,5');
    expect(
      double.parse(v(c, 'B2').replaceAll(',', '.')),
      closeTo(20.1667, 0.001),
    );
    expect(v(c, 'B3'), '20,5');
    expect(v(c, 'B4'), '3');
    expect(v(c, 'B5'), '121');
    expect(v(c, 'B6'), '35');
  });

  test('chyby: dělení nulou, cyklus, neznámá funkce, text v počtech', () {
    expect(v({'A1': '=1/0'}, 'A1'), '#DĚLENÍ_0');
    final cyc = {'A1': '=B1+1', 'B1': '=A1+1', 'C1': '=5'};
    expect(v(cyc, 'A1'), '#CYKLUS');
    expect(v(cyc, 'C1'), '5');
    expect(v({'A1': '=FOO(1)'}, 'A1'), '#NÁZEV');
    expect(v({'A1': 'ahoj', 'B1': '=A1+1'}, 'B1'), '#HODNOTA');
    expect(v({'A1': '=1+'}, 'A1'), '#SYNTAXE');
  });

  test('prázdná buňka se počítá jako nula', () {
    expect(v({'A1': '=B1+2'}, 'A1'), '2');
  });

  test('vložená tabulka z Excelu a CSV', () {
    expect(parseTable('a\tb\n1\t2'), [
      ['a', 'b'],
      ['1', '2'],
    ]);
    expect(parseTable('jméno;cena\n"Šroub; M8";12,5\n'), [
      ['jméno', 'cena'],
      ['Šroub; M8', '12,5'],
    ]);
    expect(parseTable('jen text'), [
      ['jen text'],
    ]);
    // Text s čárkami, které nejsou na každém řádku stejně: jeden sloupec.
    expect(
      parseTable('27. 12.: CRASH, stav 0, crash\njava.lang.Runtime\n  at x'),
      [
        ['27. 12.: CRASH, stav 0, crash'],
        ['java.lang.Runtime'],
        ['  at x'],
      ],
    );
    expect(parseTable('a,b\n1,2'), [
      ['a', 'b'],
      ['1', '2'],
    ]);
    expect(parseTable('a\tb\tc\n1'), [
      ['a', 'b', 'c'],
      ['1', '', ''],
    ]);
  });
}

void shiftTests() {
  test('vložení a smazání sloupce přečísluje buňky', () {
    final c = {'A1': 'a', 'B1': 'b', 'C2': 'c'};
    expect(shiftCells(c, col: 1, delta: 1), {'A1': 'a', 'C1': 'b', 'D2': 'c'});
    expect(shiftCells(c, col: 1, delta: -1), {'A1': 'a', 'B2': 'c'});
    expect(shiftCells(c, row: 0, delta: -1), {'C1': 'c'});
  });

  test('posun vzorce při kopírování', () {
    expect(shiftFormula('=A1+B2', 0, 1), '=A2+B3');
    expect(shiftFormula('=SUMA(A1:A3)*2', 1, 0), '=SUMA(B1:B3)*2');
    expect(shiftFormula(r'=A1*$B$1+C$1+$D2', 1, 2), r'=B3*$B$1+D$1+$D4');
    expect(shiftFormula('=A1', 0, -1), '=#ODKAZ');
    expect(shiftFormula('A1 text', 0, 1), 'A1 text');
    expect(shiftFormula('=PRŮMĚR(A1;B1)', 0, 1), '=PRŮMĚR(A2;B2)');
    final s = Sheet({'A1': '2', 'B1': '3', 'C1': r'=A1*$B$1'});
    expect((s.valueOf('C1') as NumberValue).value, 6);
  });
}
