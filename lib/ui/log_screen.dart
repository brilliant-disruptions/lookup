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
import 'sky/sky_thing.dart' show glyphForId;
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
              if (_tab == 0) ..._checklist(context, ref, l),
              if (_tab == 0 && l.seen.isNotEmpty)
                _CatchWall(
                  catches: l.seen.take(_shown).toList(),
                  onOpen: (s) => _showSighting(context, ref, s),
                )
              else if (_tab == 1)
                BadgeBoard(log: l),
              if (_tab == 0 && l.seen.length > _shown)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: TextButton(
                    key: const Key('log-more'),
                    onPressed: () => setState(() => _shown += 50),
                    child: Text('Show ${(l.seen.length - _shown).clamp(0, 50)} more'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Every kind of sight, greyed until it's caught: a list to work through.
  List<Widget> _checklist(BuildContext context, WidgetRef ref, SkyLog l) {
    final items = skyChecklist(l.seen);
    final got = items.where((i) => i.seen).length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Kicker('$got of ${items.length} kinds of sight', color: LookUpColors.blue),
      ),
      GroupedList(key: const Key('sky-checklist'), indent: 64, children: [
        for (final i in items)
          Opacity(
            key: Key('checklist-${i.key}'),
            opacity: i.seen ? 1 : 0.6,
            child: ListRow(
              leading: i.type != null
                  ? EventGlyph.forType(i.type, dim: !i.seen)
                  : glyphForId(i.skyId!, dim: !i.seen),
              title: i.name,
              titleColor: i.seen ? LookUpColors.white : LookUpColors.grey,
              subtitle: !i.seen
                  ? 'Not yet'
                  : i.count == 1
                      ? 'Caught ${fmtDay(i.latest!.eventTime ?? i.latest!.at)}'
                      : 'Caught ${i.count} times · last ${fmtDay(i.latest!.eventTime ?? i.latest!.at)}',
              subtitleLines: 1,
              trailing: i.seen ? const Icon(Icons.check_circle_rounded, color: LookUpColors.good, size: 20) : null,
              onTap: i.seen ? () => _showSighting(context, ref, i.latest!) : null,
            ),
          ),
      ]),
      if (l.seen.isNotEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 22, 4, 8),
          child: Kicker('Every catch'),
        ),
    ];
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
