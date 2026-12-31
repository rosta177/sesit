import 'dart:convert';
import 'dart:typed_data';

/// Přečte textové hodnoty ze souboru Preferences DataStore (Android).
///
/// Formát je protobuf `PreferenceMap { map<string, Value> preferences = 1; }`
/// a `Value` má text v poli 5. Ostatní typy hodnot se přeskočí.
Map<String, String> readDataStoreStrings(Uint8List bytes) {
  final out = <String, String>{};
  final r = _Reader(bytes, 0, bytes.length);
  while (!r.done) {
    final tag = r.varint();
    if (tag >> 3 == 1 && tag & 7 == 2) {
      final entry = r.sub();
      String? key;
      String? value;
      while (!entry.done) {
        final t = entry.varint();
        if (t >> 3 == 1 && t & 7 == 2) {
          key = entry.string();
        } else if (t >> 3 == 2 && t & 7 == 2) {
          final v = entry.sub();
          while (!v.done) {
            final vt = v.varint();
            if (vt >> 3 == 5 && vt & 7 == 2) {
              value = v.string();
            } else {
              v.skip(vt & 7);
            }
          }
        } else {
          entry.skip(t & 7);
        }
      }
      if (key != null && value != null) out[key] = value;
    } else {
      r.skip(tag & 7);
    }
  }
  return out;
}

class _Reader {
  _Reader(this.b, this.pos, this.end);

  final Uint8List b;
  int pos;
  final int end;

  bool get done => pos >= end;

  int varint() {
    var result = 0;
    var shift = 0;
    while (true) {
      if (pos >= end) throw const FormatException('Neúplný soubor');
      final byte = b[pos++];
      result |= (byte & 0x7f) << shift;
      if (byte & 0x80 == 0) return result;
      shift += 7;
    }
  }

  _Reader sub() {
    final len = varint();
    if (pos + len > end) throw const FormatException('Neúplný soubor');
    final r = _Reader(b, pos, pos + len);
    pos += len;
    return r;
  }

  String string() {
    final s = sub();
    return utf8.decode(
      Uint8List.sublistView(b, s.pos, s.end),
      allowMalformed: true,
    );
  }

  void skip(int wireType) {
    switch (wireType) {
      case 0:
        varint();
      case 1:
        pos += 8;
      case 2:
        sub();
      case 5:
        pos += 4;
      default:
        throw FormatException('Neznámý typ pole $wireType');
    }
  }
}
