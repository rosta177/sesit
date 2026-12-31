import 'dart:math';

import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  test('první klíč a přidávání na konec', () {
    expect(keyBetween(null, null), 'a0');
    expect(keyBetween('a0', null), 'a1');
    expect(keyBetween(null, 'a0'), 'Zz');
  });

  test('vložení mezi sousedy', () {
    expect(keyBetween('a0', 'a1'), 'a0V');
    expect(keyBetween('a0V', 'a1'), 'a0l');
  });

  test('tisíc přidání na konec drží krátké a rostoucí klíče', () {
    String? prev;
    for (var i = 0; i < 1000; i++) {
      final k = keyBetween(prev, null);
      if (prev != null) expect(k.compareTo(prev), greaterThan(0));
      prev = k;
    }
    expect(prev!.length, lessThanOrEqualTo(4));
  });

  test('náhodné vkládání zachová pořadí', () {
    final rnd = Random(42);
    final keys = <String>[keyBetween(null, null)];
    for (var i = 0; i < 2000; i++) {
      final pos = rnd.nextInt(keys.length + 1);
      final a = pos == 0 ? null : keys[pos - 1];
      final b = pos == keys.length ? null : keys[pos];
      final k = keyBetween(a, b);
      if (a != null) expect(k.compareTo(a), greaterThan(0), reason: '$a < $k');
      if (b != null) expect(k.compareTo(b), lessThan(0), reason: '$k < $b');
      keys.insert(pos, k);
    }
    final sorted = [...keys]..sort();
    expect(sorted, keys);
  });

  test('keysBetween vrátí n rostoucích klíčů', () {
    final ks = keysBetween('a0', 'a1', 10);
    expect(ks, hasLength(10));
    expect([...ks]..sort(), ks);
    expect(ks.first.compareTo('a0'), greaterThan(0));
    expect(ks.last.compareTo('a1'), lessThan(0));
  });

  test('neplatné pořadí vyhodí chybu', () {
    expect(() => keyBetween('a1', 'a0'), throwsArgumentError);
  });
}
