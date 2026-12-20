/// Normalizace textu pro hledání: malá písmena, bez diakritiky,
/// sloučené mezery (architektura kap. 10).
library;

const _from = 'áäčďéěëíľĺňóöôřŕšťúůüýžÁÄČĎÉĚËÍĽĹŇÓÖÔŘŔŠŤÚŮÜÝŽ';
const _to = 'aacdeeeillnooorrstuuuyzAACDEEEILLNOOORRSTUUUYZ';

final Map<int, int> _map = {
  for (var i = 0; i < _from.length; i++) _from.codeUnitAt(i): _to.codeUnitAt(i),
};

String normalizeForSearch(String input) {
  final buf = StringBuffer();
  for (final c in input.codeUnits) {
    buf.writeCharCode(_map[c] ?? c);
  }
  return buf.toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}
