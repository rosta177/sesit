/// Frakční indexy pro pořadí bloků a sešitů.
///
/// Klíč je řetězec, který se řadí obyčejným porovnáním řetězců (stejně jako
/// ve Firestore). Mezi libovolné dva klíče jde vždy vložit další, takže
/// vložení bloku mezi existující znamená zápis jediného dokumentu.
///
/// Port algoritmu z https://observablehq.com/@dgreensp/implementing-fractional-indexing
/// (stejný formát jako knihovna `fractional-indexing` v JavaScriptu): klíč
/// se skládá z celočíselné části s proměnnou délkou a zlomkové části.
/// Opakované přidávání na konec tak zvětšuje délku klíče jen logaritmicky.
library;

const String _digits =
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
final String _smallestInteger = 'A${_digits[0] * 26}';

/// Vrátí klíč, který leží ostře mezi [a] a [b].
///
/// `null` znamená začátek (pro [a]) nebo konec (pro [b]) seznamu.
String keyBetween(String? a, String? b) {
  if (a != null) _validateKey(a);
  if (b != null) _validateKey(b);
  if (a != null && b != null && a.compareTo(b) >= 0) {
    throw ArgumentError('Klíč "$a" musí být menší než "$b".');
  }
  if (a == null) {
    if (b == null) return 'a${_digits[0]}';
    final ib = _integerPart(b);
    final fb = b.substring(ib.length);
    if (ib == _smallestInteger) return ib + _midpoint('', fb);
    if (ib.compareTo(b) < 0) return ib;
    final res = _decrementInteger(ib);
    if (res == null) throw StateError('Nelze vložit před "$b".');
    return res;
  }
  if (b == null) {
    final ia = _integerPart(a);
    final fa = a.substring(ia.length);
    final i = _incrementInteger(ia);
    return i ?? ia + _midpoint(fa, null);
  }
  final ia = _integerPart(a);
  final fa = a.substring(ia.length);
  final ib = _integerPart(b);
  final fb = b.substring(ib.length);
  if (ia == ib) return ia + _midpoint(fa, fb);
  final i = _incrementInteger(ia);
  if (i == null) throw StateError('Nelze vložit za "$a".');
  if (i.compareTo(b) < 0) return i;
  return ia + _midpoint(fa, null);
}

/// Vrátí [n] rostoucích klíčů mezi [a] a [b].
List<String> keysBetween(String? a, String? b, int n) {
  if (n <= 0) return const [];
  if (n == 1) return [keyBetween(a, b)];
  if (b == null) {
    final keys = <String>[];
    var prev = a;
    for (var i = 0; i < n; i++) {
      prev = keyBetween(prev, null);
      keys.add(prev);
    }
    return keys;
  }
  if (a == null) {
    final keys = <String>[];
    var next = b;
    for (var i = 0; i < n; i++) {
      next = keyBetween(null, next);
      keys.add(next);
    }
    return keys.reversed.toList();
  }
  final mid = n ~/ 2;
  final c = keyBetween(a, b);
  return [...keysBetween(a, c, mid), c, ...keysBetween(c, b, n - mid - 1)];
}

String _midpoint(String a, String? b) {
  final zero = _digits[0];
  if (b != null && a.compareTo(b) >= 0) {
    throw ArgumentError('$a >= $b');
  }
  if ((a.isNotEmpty && a[a.length - 1] == zero) ||
      (b != null && b.isNotEmpty && b[b.length - 1] == zero)) {
    throw ArgumentError('Zlomková část nesmí končit nulou.');
  }
  if (b != null) {
    var n = 0;
    while (n < b.length && (n < a.length ? a[n] : zero) == b[n]) {
      n++;
    }
    if (n > 0) {
      return b.substring(0, n) +
          _midpoint(n < a.length ? a.substring(n) : '', b.substring(n));
    }
  }
  final digitA = a.isNotEmpty ? _digits.indexOf(a[0]) : 0;
  final digitB = b != null ? _digits.indexOf(b[0]) : _digits.length;
  if (digitB - digitA > 1) {
    return _digits[((digitA + digitB) / 2).round()];
  }
  if (b != null && b.length > 1) return b.substring(0, 1);
  return _digits[digitA] + _midpoint(a.length > 1 ? a.substring(1) : '', null);
}

int _integerLength(String head) {
  final c = head.codeUnitAt(0);
  if (c >= 0x61 && c <= 0x7a) return c - 0x61 + 2; // a–z
  if (c >= 0x41 && c <= 0x5a) return 0x5a - c + 2; // A–Z
  throw ArgumentError('Neplatný začátek klíče: $head');
}

String _integerPart(String key) {
  final len = _integerLength(key[0]);
  if (len > key.length) throw ArgumentError('Neplatný klíč: $key');
  return key.substring(0, len);
}

void _validateKey(String key) {
  if (key.isEmpty) throw ArgumentError('Prázdný klíč.');
  if (key == _smallestInteger) throw ArgumentError('Neplatný klíč: $key');
  final i = _integerPart(key);
  final f = key.substring(i.length);
  if (f.isNotEmpty && f[f.length - 1] == _digits[0]) {
    throw ArgumentError('Neplatný klíč: $key');
  }
}

String? _incrementInteger(String x) {
  final head = x[0];
  final digs = x.substring(1).split('');
  var carry = true;
  for (var i = digs.length - 1; carry && i >= 0; i--) {
    final d = _digits.indexOf(digs[i]) + 1;
    if (d == _digits.length) {
      digs[i] = _digits[0];
    } else {
      digs[i] = _digits[d];
      carry = false;
    }
  }
  if (carry) {
    if (head == 'Z') return 'a${_digits[0]}';
    if (head == 'z') return null;
    final h = String.fromCharCode(head.codeUnitAt(0) + 1);
    if (h.compareTo('a') > 0) {
      digs.add(_digits[0]);
    } else {
      digs.removeLast();
    }
    return h + digs.join();
  }
  return head + digs.join();
}

String? _decrementInteger(String x) {
  final head = x[0];
  final digs = x.substring(1).split('');
  final last = _digits[_digits.length - 1];
  var borrow = true;
  for (var i = digs.length - 1; borrow && i >= 0; i--) {
    final d = _digits.indexOf(digs[i]) - 1;
    if (d == -1) {
      digs[i] = last;
    } else {
      digs[i] = _digits[d];
      borrow = false;
    }
  }
  if (borrow) {
    if (head == 'a') return 'Z$last';
    if (head == 'A') return null;
    final h = String.fromCharCode(head.codeUnitAt(0) - 1);
    if (h.compareTo('Z') < 0) {
      digs.add(last);
    } else {
      digs.removeLast();
    }
    return h + digs.join();
  }
  return head + digs.join();
}
