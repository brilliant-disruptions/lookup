/// Find something's search: a field at the top, a few "Try" names before
/// anything is typed, then everything LookUp knows in the sky that matches,
/// each with tonight's verdict. The letters typed are drawn bold.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/plan/night_plan.dart';
import '../../domain/sky/catalog.dart';
import '../../domain/sky/sky_search.dart';
import '../../domain/sky/tonight.dart';
import '../kit/kit.dart';
import '../theme.dart';
import 'sky_thing.dart';

/// The field. Rounded and dark like the rest of the page, with a clear
/// button once something's typed.
class SkySearchField extends StatelessWidget {
  const SkySearchField({super.key, required this.controller, required this.onChanged, this.autofocus = false});
  final TextEditingController controller;

  /// Keyboard up on arrival (from Explore's search button).
  final bool autofocus;
  final ValueChanged<String> onChanged;

  static const fieldKey = Key('sky-search');

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          key: fieldKey,
          controller: controller,
          onChanged: onChanged,
          autofocus: autofocus,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          style: const TextStyle(fontSize: 16, color: LookUpColors.white),
          decoration: InputDecoration(
            hintText: 'Search the sky: Saturn, Orion…',
            prefixIcon: const Icon(Icons.search_rounded, color: LookUpColors.greyDim),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.cancel_rounded, size: 20, color: LookUpColors.greyDim),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
          ),
        ),
      );
}

/// A few names to try before typing: what's worth finding tonight.
class SkySearchTry extends StatelessWidget {
  const SkySearchTry({super.key, required this.names, required this.onPick});
  final List<String> names;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    if (names.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        const Text('Try', style: TextStyle(fontSize: 13, color: LookUpColors.greyDim, fontWeight: FontWeight.w600)),
        for (final n in names)
          Semantics(
            button: true,
            label: 'Search for $n',
            excludeSemantics: true,
            child: InkWell(
              key: Key('sky-try-$n'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => onPick(n),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: LookUpColors.glass,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: LookUpColors.line),
                ),
                child: Text(n, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: LookUpColors.white)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Everything search can find, as things: the Moon and planets from
/// tonight's plan, then every constellation, showpiece and named star from
/// [pool]. What can be seen tonight comes first, so it wins ties.
List<SkyThing> skySearchThings({
  required SkyThing moon,
  required List<SkyThing> planets,
  required ({List<ConstellationTonight> constellations, List<ShowpieceTonight> showpieces, List<StarTonight> stars}) pool,
  required SkyCatalog catalog,
  required double lat,
  required double lon,
}) {
  final all = [
    moon,
    ...planets,
    for (final c in pool.constellations) SkyThing.constellation(c, lat, lon, catalog),
    for (final s in pool.showpieces) SkyThing.showpiece(s, lat, lon),
    for (final s in pool.stars) SkyThing.star(s.star, lat, lon, sighting: s.sighting),
  ];
  return [...all.where((x) => x.seeable), ...all.where((x) => !x.seeable)];
}

/// The everyday names a thing also goes by ("Big Dipper"; "The Hunter").
List<String> skyAliases(SkyThing x) {
  final key = x.id.startsWith('con:') ? x.id.substring(4) : x.id;
  final meaning = x.kind.startsWith('Constellation · ') ? x.kind.substring('Constellation · '.length) : null;
  return [...?skySearchAliases[key], ?meaning];
}

/// The results, or a kind line when nothing matches.
class SkySearchResults extends StatelessWidget {
  const SkySearchResults({super.key, required this.query, required this.hits, required this.onOpen});
  final String query;
  final List<SkySearchHit<SkyThing>> hits;
  final ValueChanged<SkyThing> onOpen;

  @override
  Widget build(BuildContext context) {
    if (hits.isEmpty) {
      return Padding(
        key: const Key('sky-search-none'),
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
        child: Text(
          'Nothing called "${query.trim()}" in LookUp\'s sky. Try a planet, a constellation or a bright star.',
          style: const TextStyle(color: LookUpColors.grey, height: 1.4),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(hits.length == 1 ? '1 match' : '${hits.length} matches',
            style: const TextStyle(fontSize: 13, color: LookUpColors.greyDim, fontWeight: FontWeight.w600)),
      ),
      GroupedList(indent: 64, children: [
        for (final h in hits) _ResultRow(h, onTap: () => onOpen(h.item)),
      ]),
    ]);
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.hit, {required this.onTap});
  final SkySearchHit<SkyThing> hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final x = hit.item;
    final v = x.sighting?.verdict;
    // What it is, then tonight's answer: "Constellation · Best 9:40 PM, south".
    final kind = x.id == SkyId.moon ? 'Moon' : x.kind.split(' · ').first;
    final also = hit.via == null ? '' : '${hit.via} · ';
    return ListRow(
      key: Key('sky-result-${x.id}'),
      leading: thingGlyph(x),
      title: x.name,
      titleMatch: hit.start < 0 ? null : TextRange(start: hit.start, end: hit.end),
      // With a match, the rest of the name steps back so the typed part
      // stands out; through an everyday name, the whole name is plain.
      titleColor: hit.start < 0
          ? (x.seeable ? LookUpColors.white : LookUpColors.grey)
          : (x.seeable ? LookUpColors.grey : LookUpColors.greyDim),
      subtitle: '$also$kind · ${x.id == SkyId.moon ? x.kind : x.status}',
      // Two lines, so the time is never what's cut off.
      subtitleLines: 2,
      onTap: onTap,
      chevron: true,
      trailing: v != null && x.whyNot == null
          ? Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: verdictColor(v)))
          : null,
    );
  }
}
