import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/plan/night_plan.dart';
import '../domain/sky/direction.dart';
import '../state/plan_state.dart';
import '../state/providers.dart';
import '../state/sky_state.dart';
import 'format.dart';
import 'kit/kit.dart';
import 'plan_screen.dart';
import 'sky/object_sheet.dart';
import 'sky/sky_thing.dart';
import 'theme.dart';

Future<void> openFavourites(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FavouritesScreen()));

/// What they follow, soonest first: tonight, or the next good night.
class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favourites = ref.watch(favouritesAheadProvider).value ?? const <FavouriteOutlook>[];
    final footnote = Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      child: Text(
        favourites.isEmpty
            ? 'Open Explore, tap a planet, the Moon or a constellation, and tap the heart. '
                  'It shows up here with its next good night.'
            : 'Tap the heart on anything in Explore to add or remove it. Following something never sends alerts.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: LookUpColors.greyDim, fontSize: 12.5, height: 1.4),
      ),
    );
    if (favourites.isEmpty) {
      return PageScaffold(
        title: 'Your favourites',
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nothing followed yet', style: display(22, weight: FontWeight.w600)),
                const SizedBox(height: 8),
                const Text(
                  'Follow the things you love seeing and we\'ll tell you their next good night.',
                  style: TextStyle(color: LookUpColors.grey, height: 1.45),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    ref.read(homeTabProvider.notifier).set(HomeTab.explore);
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                  icon: const Icon(Icons.explore_rounded, size: 18),
                  label: const Text('Open Explore'),
                ),
              ],
            ),
          ),
          footnote,
        ],
      );
    }
    final nights = ref.watch(nightsAheadProvider).value;
    final catalog = ref.watch(skyCatalogProvider).value;
    final s = ref.watch(settingsProvider).value;
    if (nights == null || catalog == null || s?.latitude == null) {
      return const PageScaffold(
        title: 'Your favourites',
        children: [
          Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }
    final things = <int, Map<String, SkyThing>>{};
    final sorted = [...favourites]..sort((a, b) => (a.night ?? nightsAhead).compareTo(b.night ?? nightsAhead));
    Widget row(FavouriteOutlook f) {
      final night = f.night;
      final thing = night == null
          ? null
          : things.putIfAbsent(night, () => skyThingsOf(nights[night], s!.latitude!, s.longitude!, catalog))[f.id];
      final v = thing?.sighting?.verdict;
      return ListRow(
        key: Key('favourite-${f.id}'),
        leading: glyphForId(f.id, dim: night == null),
        title: skyName(f.id, catalog),
        titleColor: night == null ? LookUpColors.grey : null,
        // The section already says the night; the row says when and where.
        subtitle: night == 0 ? favouriteWhen(f, nights[0]).replaceFirst('Tonight · b', 'B') : favouriteWhen(f, night == null ? null : nights[night]),
        // Two lines, so the time and the direction are never what's cut off.
        subtitleLines: 2,
        trailing: night == 0 && v != null && thing?.whyNot == null
            ? Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: verdictColor(v)))
            : null,
        chevron: night != null,
        onTap: night == null
            ? null
            : night == 0 && thing != null
            ? () => showObjectSheet(context, thing)
            : () => openPlan(context, night: night),
      );
    }

    // Grouped by when, like a list of plans: tonight, this week, later, and
    // what isn't well placed in the next two weeks.
    final groups = [
      ('Tonight', sorted.where((f) => f.night == 0).toList(), true),
      ('This week', sorted.where((f) => f.night != null && f.night! >= 1 && f.night! <= 6).toList(), false),
      ('Later', sorted.where((f) => f.night != null && f.night! >= 7).toList(), false),
      ('Not well placed soon', sorted.where((f) => f.night == null).toList(), false),
    ];
    final tonight = groups.first.$2.length;
    return PageScaffold(
      title: 'Your favourites',
      subtitle: tonight == 0
          ? 'None up tonight'
          : tonight == sorted.length
          ? (sorted.length == 1 ? 'Up tonight' : 'All ${sorted.length} up tonight')
          : '$tonight of ${sorted.length} up tonight',
      children: [
        for (final (i, (name, list, live)) in groups.where((g) => g.$2.isNotEmpty).indexed) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(4, i == 0 ? 4 : 22, 4, 8),
            child: Kicker(name, key: Key('favourites-$name'), color: live ? LookUpColors.good : LookUpColors.grey, live: live),
          ),
          GroupedList(indent: 64, children: [for (final f in list) row(f)]),
        ],
        footnote,
      ],
    );
  }
}

/// "Tonight · best 9:40 PM, southeast", "Thursday · best 4:10 AM, east".
String favouriteWhen(FavouriteOutlook f, NightPlan? plan) {
  final s = f.sighting;
  if (f.night == null || s == null) return 'Not well placed in the next two weeks';
  final day = switch (f.night!) {
    0 => 'Tonight',
    1 => 'Tomorrow night',
    _ => plan?.window == null ? 'In ${f.night} nights' : fmtDay(plan!.window!.start),
  };
  return '$day · best ${fmtTime(s.best)}, ${compassWord(s.azDeg)}';
}
