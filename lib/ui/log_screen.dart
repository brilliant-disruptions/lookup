import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../domain/log/sighting.dart';
import '../domain/log/sky_log.dart';
import '../domain/models/sky_event.dart';
import '../services/photo_store.dart';
import '../state/providers.dart';
import 'format.dart';
import 'badges/badge_board.dart';
import 'keep_catch.dart';
import 'kit/kit.dart';
import 'settings_screen.dart';
import 'starter_card.dart';
import '../domain/log/checklist.dart';
import '../domain/log/log_order.dart';
import '../state/sky_state.dart';
import 'sky/sky_thing.dart';
import 'theme.dart';
import 'year_card.dart';

/// Your sky log: what you've seen and the badges you've earned.
class LogScreen extends ConsumerStatefulWidget {
  const LogScreen({super.key});

  @override
  ConsumerState<LogScreen> createState() => _LogScreenState();

  static String _typeLabel(SkyEventType? t) => _LogScreenState._typeLabel(t);
}

class _LogScreenState extends ConsumerState<LogScreen> {
  int _tab = 0;

  /// How many catches are on screen; "Show more" adds a page. Every catch
  /// is kept, so every catch can be reached.
  int _shown = 50;

  /// Seen opens on the newest few pictures; "See all" shows every catch.
  bool _allCatches = false;

  /// "Still to catch" opens on its soonest few; the rest wait to be asked for.
  bool _allToCatch = false;

  /// How many pictures and how many kinds still to catch show before the
  /// fold: two rows of three pictures, one row of four kinds.
  static const _firstPictures = 6, _firstToCatch = 4;

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(skyLogProvider);
    final top = MediaQuery.paddingOf(context).top + AppHeader.height;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AppHeader(title: Text('Sky log'), actions: [SettingsButton()]),
      body: SkyBackdrop(
        stars: false,
        glow: LookUpColors.violet,
        child: log.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => LoadTrouble(what: 'Your Log didn\'t load.', onRetry: () => ref.invalidate(skyLogProvider)),
          data: (l) => ListView(
            padding: EdgeInsets.fromLTRB(16, top + 14, 16, tabBarClearance(context)),
            children: [
              Rise(
                index: 0,
                child: GlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: IntrinsicHeight(
                    child: Row(children: [
                      Expanded(child: StatTile(k: 'Seen', v: '${l.total}', align: CrossAxisAlignment.center)),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: StatTile(k: 'Badges', v: '${l.earnedCount}/${l.badges.length}', align: CrossAxisAlignment.center),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: StatTile(
                          k: 'Hit rate',
                          v: l.hitRate == null ? '–' : '${(l.hitRate! * 100).round()}%',
                          align: CrossAxisAlignment.center,
                          valueColor: LookUpColors.blue,
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              ..._yearCard(context, ref),
              // Something to go and catch while the Log is empty; gone once all three are seen.
              const StarterSkyCard(padding: EdgeInsets.only(top: 16)),
              if (l.total == 0)
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 20, 4, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(
                      'Nothing caught yet. Tap Pip, follow it to something in the sky, and tap Pip again to catch it. Every catch lands here.',
                      style: TextStyle(color: LookUpColors.grey, height: 1.45),
                    ),
                    SizedBox(height: 12),
                    // The button itself is in Settings › Photos; here, just where to find it.
                    Text('New phone? Bring your catches back from Photos in Settings.', style: TextStyle(color: LookUpColors.grey, fontSize: 13.5)),
                  ]),
                ),
              const SizedBox(height: 24),
              SegmentedTabs(
                labels: const ['Seen', 'Badges'],
                counts: [l.total, l.earnedCount],
                index: _tab,
                onSelect: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 12),
              if (_tab == 0) ..._seen(context, ref, l) else BadgeBoard(log: l),
            ],
          ),
        ),
      ),
    );
  }

  /// The Seen tab: their pictures first (newest few, then all on asking),
  /// then the kinds of sight they've caught, then what's still to catch,
  /// soonest first, with the rest folded away.
  List<Widget> _seen(BuildContext context, WidgetRef ref, SkyLog l) {
    final items = skyChecklist(l.seen);
    final now = DateTime.now();
    final chances = _chances(ref, items, now);
    final g = checklistGroups(items, chances);
    final pictures = _allCatches ? l.seen.take(_shown).toList() : l.seen.take(_firstPictures).toList();
    final toCatch = _allToCatch ? g.toCatch : g.toCatch.take(_firstToCatch).toList();
    return [
      if (l.seen.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 6),
          child: Row(children: [
            const Expanded(child: Kicker('Your catches', color: LookUpColors.blue)),
            if (l.seen.length > _firstPictures)
              TextButton(
                key: const Key('log-all-catches'),
                onPressed: () => setState(() => _allCatches = !_allCatches),
                child: Text(_allCatches ? 'Show fewer' : 'See all ${l.seen.length}'),
              ),
          ]),
        ),
        if (_allCatches)
          _CatchWall(catches: pictures, onOpen: (s) => _showSighting(context, ref, s))
        else
          GridView.count(
            key: const Key('catch-wall'),
            crossAxisCount: 3,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            children: [for (final s in pictures) _CatchTile(s: s, onTap: () => _showSighting(context, ref, s))],
          ),
        if (_allCatches && l.seen.length > _shown)
          TextButton(
            key: const Key('log-more'),
            onPressed: () => setState(() => _shown += 50),
            child: Text('Show ${(l.seen.length - _shown).clamp(0, 50)} more'),
          ),
        const SizedBox(height: 22),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Kicker('${g.caught.length} of ${items.length} kinds of sight', color: LookUpColors.blue),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: items.isEmpty ? 0 : g.caught.length / items.length,
            minHeight: 6,
            backgroundColor: LookUpColors.line,
            color: LookUpColors.good,
          ),
        ),
      ),
      if (g.caught.isNotEmpty)
        _KindGrid(
          key: const Key('kinds-caught'),
          children: [
            for (final i in g.caught)
              _KindTile(item: i, line: i.count > 1 ? '×${i.count}' : null, onTap: () => _showSighting(context, ref, i.latest!)),
          ],
        ),
      if (g.toCatch.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Kicker('Still to catch'),
        ),
        _KindGrid(
          key: const Key('kinds-to-catch'),
          children: [for (final i in toCatch) _KindTile(item: i, line: _chanceWords(chances[i.key], now))],
        ),
        if (g.toCatch.length > _firstToCatch)
          Center(
            child: TextButton(
              key: const Key('log-all-to-catch'),
              onPressed: () => setState(() => _allToCatch = !_allToCatch),
              child: Text(_allToCatch ? 'Show fewer' : 'Show the other ${g.toCatch.length - _firstToCatch}'),
            ),
          ),
      ],
    ];
  }

  /// When each kind still to catch can next be seen: an event's peak for
  /// event kinds, now for things on tonight's map you can see tonight.
  Map<String, DateTime> _chances(WidgetRef ref, List<ChecklistItem> items, DateTime now) {
    final events = ref.watch(homeProvider).value?.events ?? const <SkyEvent>[];
    final out = <String, DateTime>{
      for (final i in items)
        if (!i.seen)
          if (kindChance(i, events, now) case final e?) i.key: e.peak,
    };
    final t = ref.watch(tonightSkyProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final catalog = ref.watch(skyCatalogProvider).value;
    final (lat, lon) = (settings?.latitude, settings?.longitude);
    if (t == null || lat == null || lon == null) return out;
    final up = <String>{
      if (SkyThing.moon(t.moon, lat, lon).seeable) 'moon',
      for (final p in t.planets)
        if (SkyThing.planet(p, lat, lon) case final x when x.seeable) x.id,
      if (catalog != null && t.constellations.any((c) => SkyThing.constellation(c, lat, lon, catalog).seeable)) 'constellation',
      if (t.showpieces.any((s) => SkyThing.showpiece(s, lat, lon).seeable)) 'showpiece',
    };
    for (final i in items) {
      if (!i.seen && up.contains(i.key)) out[i.key] = now.toUtc();
    }
    return out;
  }

  /// "Tonight" for something up now or later today, else its day.
  static String? _chanceWords(DateTime? at, DateTime now) {
    if (at == null) return null;
    final l = at.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(l.year, l.month, l.day) == today && (l.hour >= 17 || !at.isAfter(now.toUtc())) ? 'Tonight' : fmtDay(at);
  }

  List<Widget> _yearCard(BuildContext context, WidgetRef ref) {
    final r = ref.watch(yearReviewProvider).value;
    if (r == null) return const [];
    return [
      const SizedBox(height: 12),
      Rise(
        index: 1,
        child: GlassCard(
          tint: LookUpColors.violet,
          onTap: () => showYearCard(context, r),
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Kicker('Your ${r.year} in the sky', color: LookUpColors.violet),
                const SizedBox(height: 4),
                Text('${r.seen} seen over ${r.nights} night${r.nights == 1 ? '' : 's'} out', style: display(19, weight: FontWeight.w600)),
              ]),
            ),
            CircleButton(icon: Icons.ios_share_rounded, tooltip: 'Share your year', onPressed: () => showYearCard(context, r)),
          ]),
        ),
      ),
    ];
  }

  static Future<void> _showSighting(BuildContext context, WidgetRef ref, Sighting s) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _SightingSheet(s),
      );

  static String _typeLabel(SkyEventType? t) => switch (t) {
        SkyEventType.iss => 'ISS',
        SkyEventType.tiangong => 'Tiangong',
        SkyEventType.starlinkTrain => 'Starlink train',
        SkyEventType.auroraNow || SkyEventType.auroraOutlook => 'Aurora',
        SkyEventType.meteorShower => 'Meteor shower',
        SkyEventType.lunarEclipse => 'Lunar eclipse',
        SkyEventType.fullMoonRise => 'Full Moon',
        SkyEventType.moonPhase => 'Half Moon',
        SkyEventType.solarEclipse => 'Solar eclipse',
        SkyEventType.planetPairing => 'Planet pairing',
        SkyEventType.gathering => 'Memorable moment',
        SkyEventType.occultation || SkyEventType.occultationNear => 'Occultation',
        SkyEventType.rocketLaunch => 'Rocket launch',
        SkyEventType.issTransit => 'Station transit',
        SkyEventType.satellitePass => 'Satellite',
        SkyEventType.planetHighlight => 'Planet',
        SkyEventType.skyObject => 'Sky object',
        SkyEventType.comet => 'Comet',
        SkyEventType.nova => 'Nova',
        null => 'Sky event',
      };
}

/// A kind's name on a small tile: no "The" or "A", and a shorter way of
/// saying the long ones, so a single word never breaks across lines.
String _shortName(ChecklistItem i) => switch (i.key) {
      'constellation' => 'Star pattern',
      'issTransit' => 'Station transit',
      'occultation' => 'Moon covers a star',
      'satellitePass' => 'Satellite',
      'planetPairing' => 'Planet pair',
      _ => switch (i.name.replaceFirst(RegExp(r'^(The|A|An) '), '')) {
          '' => i.name,
          final n => n[0].toUpperCase() + n.substring(1),
        },
    };

/// Kinds of sight as tiles, four to a row.
class _KindGrid extends StatelessWidget {
  const _KindGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        // Room for two lines of name and a line under it, larger text too.
        childAspectRatio: 0.72 / (1 + (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(0.0, 0.6)),
        children: children,
      );
}

/// One kind of sight: its mark and name, bright with a count once caught
/// (a tap opens the latest catch), faded with its next chance until then.
class _KindTile extends StatelessWidget {
  const _KindTile({required this.item, this.line, this.onTap});
  final ChecklistItem item;
  final String? line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final glyph = i.type != null ? EventGlyph.forType(i.type, dim: !i.seen) : glyphForId(i.skyId!, dim: !i.seen);
    final tile = Container(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
      decoration: BoxDecoration(
        color: LookUpColors.panel.withValues(alpha: i.seen ? 0.9 : 0.5),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: LookUpColors.line),
      ),
      child: Column(children: [
        glyph,
        const SizedBox(height: 6),
        Text(
          _shortName(i),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.2, color: i.seen ? LookUpColors.white : LookUpColors.grey),
        ),
        if (line != null)
          Text(line!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: i.seen ? LookUpColors.good : LookUpColors.greyDim)),
      ]),
    );
    return Semantics(
      button: onTap != null,
      label: i.seen
          ? '${i.name}, caught${i.count > 1 ? ' ${i.count} times' : ''}'
          : '${i.name}, not caught yet${line == null ? '' : '. Next chance: $line'}',
      excludeSemantics: true,
      child: Opacity(
        key: Key('checklist-${i.key}'),
        opacity: i.seen ? 1 : 0.7,
        child: onTap == null ? tile : Pressable(onTap: onTap, child: tile),
      ),
    );
  }
}

/// Every catch as a wall of their own pictures, a month to a group, newest
/// first. A catch with no picture gets its sight's mark on its colour.
class _CatchWall extends StatelessWidget {
  const _CatchWall({required this.catches, required this.onOpen});
  final List<Sighting> catches;
  final ValueChanged<Sighting> onOpen;

  @override
  Widget build(BuildContext context) {
    final months = <DateTime, List<Sighting>>{};
    for (final s in catches) {
      final t = (s.eventTime ?? s.at).toLocal();
      months.putIfAbsent(DateTime(t.year, t.month), () => []).add(s);
    }
    final thisYear = DateTime.now().year;
    return Column(key: const Key('catch-wall'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final MapEntry(key: m, value: list) in months.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Row(children: [
            Text(m.year == thisYear ? _monthName(m.month) : '${_monthName(m.month)} ${m.year}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Text('${list.length}', style: const TextStyle(fontSize: 13, color: LookUpColors.greyDim)),
          ]),
        ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 14),
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: [for (final s in list) _CatchTile(s: s, onTap: () => onOpen(s))],
        ),
      ],
    ]);
  }

  static String _monthName(int m) =>
      const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m - 1];
}

class _CatchTile extends StatelessWidget {
  const _CatchTile({required this.s, required this.onTap});
  final Sighting s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = s.inferredType;
    final colour = eventStyle(t).color;
    final hasPicture = s.photo != null || s.photoAsset != null;
    final when = s.eventTime ?? s.at;
    return Semantics(
      button: true,
      label: '${LogScreen._typeLabel(t)}, ${fmtDay(when)}',
      excludeSemantics: true,
      child: Pressable(
        key: Key('catch-${s.eventId}'),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.md),
          child: Stack(fit: StackFit.expand, children: [
            if (hasPicture)
              SightingPicture(photo: s.photo, asset: s.photoAsset)
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.3),
                    colors: [colour.withValues(alpha: 0.32), LookUpColors.panelRaised],
                  ),
                ),
                child: Align(alignment: const Alignment(0, -0.25), child: EventGlyph.forType(t, size: 36)),
              ),
            // The words sit on a shade so they read over any picture.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC04060B)],
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 6,
              bottom: 6,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(LogScreen._typeLabel(t),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.15)),
                Text(fmtDay(when),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: LookUpColors.grey, height: 1.2)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One sighting: the photo (or a button to add one) and the details.
class _SightingSheet extends ConsumerStatefulWidget {
  const _SightingSheet(this.s);
  final Sighting s;
  @override
  ConsumerState<_SightingSheet> createState() => _SightingSheetState();
}

class _SightingSheetState extends ConsumerState<_SightingSheet> {
  late String? _photo = widget.s.photo;
  late String? _asset = widget.s.photoAsset;

  Future<void> _pick() async {
    try {
      final name = await const PhotoStore().pickFor(widget.s.eventId);
      if (name == null) return;
      final old = _photo;
      await ref.read(storeProvider).setPhoto(widget.s.eventId, name);
      if (old != null) await const PhotoStore().delete(old);
      ref.invalidate(skyLogProvider);
      if (mounted) {
        setState(() {
          _photo = name;
          _asset = null;
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Couldn\'t open your photos. Check Photos access in Settings.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            EventGlyph.forType(s.inferredType, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(LogScreen._typeLabel(s.inferredType), style: display(26, weight: FontWeight.w700))),
          ]),
          const SizedBox(height: 10),
          Text([
            fmtDay(s.eventTime ?? s.at),
            fmtTime(s.eventTime ?? s.at),
            if (s.place != null && s.place!.isNotEmpty) s.place!,
          ].join(' · '), style: numeric(size: 14, color: LookUpColors.grey)),
          const SizedBox(height: 16),
          if (_photo != null || _asset != null) SightingPicture(photo: _photo, asset: _asset, large: true),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.add_a_photo_rounded),
            label: Text(_photo == null ? 'Add your photo' : 'Replace photo'),
          ),
        ]),
      ),
    );
  }
}
