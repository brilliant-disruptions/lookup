/// Finding one thing in the sky by name: "sat" finds Saturn, "hunter" finds
/// Orion, "M42" the Orion Nebula, "big dipper" Ursa Major.
library;

/// Everyday names people search for that aren't the chart name. Keyed by
/// the thing's id (constellations by IAU abbreviation, showpieces by id).
const skySearchAliases = <String, List<String>>{
  'UMa': ['Big Dipper', 'Plough', 'Great Bear'],
  'UMi': ['Little Dipper', 'Little Bear'],
  'Ori': ['The Hunter'],
  'Cyg': ['Northern Cross', 'Swan'],
  'Sco': ['Scorpion'],
  'Sgr': ['Teapot', 'Archer'],
  'Cas': ['The W'],
  'Leo': ['Lion'],
  'Tau': ['Bull'],
  'Gem': ['Twins'],
  'CMa': ['Great Dog'],
  'Cru': ['Southern Cross'],
  'm45': ['Seven Sisters', 'Subaru', 'M45'],
  'm42': ['M42'],
  'm31': ['M31'],
  'm44': ['M44', 'Praesepe'],
  'm13': ['M13'],
  'm7': ['M7'],
  'milky-way': ['Galactic centre', 'Galactic center'],
  'moon': ['Moon'],
};

/// One match: [item], where the query sits in its name ([start], [end];
/// both -1 when it matched another name), and [via], that other name.
class SkySearchHit<T> {
  const SkySearchHit(this.item, {required this.start, required this.end, this.via});
  final T item;
  final int start, end;
  final String? via;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Strips a leading "the " so "the moon" and "moon" ask the same thing.
String _bare(String s) => s.startsWith('the ') ? s.substring(4) : s;

/// How well [q] fits [name]: 0 exact, 1 the name starts with it, 2 a word
/// in it does, 3 anywhere inside; null for no match. Returns where, too.
(int, int)? _fit(String q, String name) {
  final n = _norm(name);
  final b = _bare(n);
  final offset = n.length - b.length;
  if (n == q) return (0, 0);
  if (b == q) return (0, offset);
  if (b.startsWith(q)) return (1, offset);
  final word = RegExp('(^|[ \\-])${RegExp.escape(q)}').firstMatch(n);
  if (word != null) return (2, word.start == 0 ? 0 : word.start + 1);
  final i = n.indexOf(q);
  return i < 0 ? null : (3, i);
}

/// The things in [items] that match [query], best first: whole name, then
/// names that start with it, then a word that does, then anywhere inside;
/// a match on the chart name beats one on an everyday name ([aliases]).
/// Ties keep the order of [items], so put what's up tonight first.
List<SkySearchHit<T>> searchSky<T>(
  String query,
  Iterable<T> items, {
  required String Function(T) name,
  List<String> Function(T)? aliases,
}) {
  final q = _bare(_norm(query));
  if (q.isEmpty) return const [];
  final scored = <(int, int, SkySearchHit<T>)>[];
  var i = 0;
  for (final x in items) {
    final order = i++;
    final n = name(x);
    final own = _fit(q, n);
    if (own != null) {
      // Names are matched in lower case and spacing tidied; map back only
      // when that kept the name's length (it nearly always does).
      final exact = _norm(n).length == n.length;
      scored.add((own.$1 * 2, order,
          SkySearchHit(x, start: exact ? own.$2 : -1, end: exact ? own.$2 + q.length.clamp(0, n.length - own.$2) : -1)));
      continue;
    }
    for (final a in aliases?.call(x) ?? const <String>[]) {
      final f = _fit(q, a);
      if (f != null) {
        scored.add((f.$1 * 2 + 1, order, SkySearchHit(x, start: -1, end: -1, via: a)));
        break;
      }
    }
  }
  scored.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final s in scored) s.$3];
}
