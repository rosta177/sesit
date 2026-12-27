import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  test('formáty čísel česky', () {
    const n = NumberValue(1234.5);
    expect(const CellFormat().display(n), '1234,5');
    expect(const CellFormat(kind: NumberKind.number).display(n), '1\u00a0235');
    expect(
      const CellFormat(kind: NumberKind.currency).display(n),
      '1\u00a0234,50 Kč',
    );
    expect(
      const CellFormat(
        kind: NumberKind.percent,
        decimals: 1,
      ).display(const NumberValue(0.256)),
      '25,6 %',
    );
    expect(
      const CellFormat(decimals: 2).display(const NumberValue(-3)),
      '-3,00',
    );
    expect(
      const CellFormat(kind: NumberKind.currency).display(const TextValue('x')),
      'x',
    );
  });

  test('formát se uloží a načte', () {
    const f = CellFormat(
      kind: NumberKind.currency,
      decimals: 0,
      bold: true,
      align: CellAlign.center,
      color: 0xFFFF0000,
    );
    final back = CellFormat.fromJson(f.toJson());
    expect(back.toJson(), f.toJson());
    expect(const CellFormat().isDefault, isTrue);
    expect(const CellFormat().toJson(), isEmpty);
  });

  test('datum', () {
    final sheet = Sheet(const {
      'A1': '27.12.2026',
      'A2': '=A1+7',
      'A3': '31.2.2026',
    });
    expect(sheet.valueOf('A1').display, '27. 12. 2026');
    expect(
      const CellFormat(kind: NumberKind.date).display(sheet.valueOf('A2')),
      '3. 1. 2027',
    );
    expect(sheet.valueOf('A3'), isA<TextValue>());
    expect(dateToSerial(DateTime(2026, 1, 1)), 46023);
  });
}
