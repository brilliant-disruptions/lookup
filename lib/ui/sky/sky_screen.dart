import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/sky_event.dart';
import '../../domain/plan/night_plan.dart';
import '../../domain/plus/free_plan.dart';
import '../../domain/sky/calendar.dart';
import '../../domain/sky/catalog.dart';
import '../../domain/sky/history.dart';
import '../../domain/sky/sky_search.dart';
import '../../domain/sky/visibility.dart';
import '../../state/providers.dart';
import '../../state/sky_state.dart';
import '../format.dart';
import '../look_sheet.dart';
import '../paywall_sheet.dart';
import '../kit/kit.dart';
import '../places_screen.dart';
import '../settings_screen.dart';
import '../theme.dart';
import 'more_sky_screen.dart';
import 'object_sheet.dart';
import 'sky_camera_screen.dart';
import 'sky_dome.dart';
import 'sky_panorama.dart';
import 'sky_search.dart';
import 'sky_thing.dart';
import 'sky_track.dart';
import 'time_travel_sheet.dart';
import 'up_tonight.dart';

/// Which of Explore's pages this is.
enum SkyMode {
  /// The tab: what to look for tonight, the live map with search in the
  /// header and time on its Live line, and a row to the rest.
  simple,

  /// "Find something": the Moon and everything worth finding (planets,
  /// constellations, showpieces), each with tonight's verdict.
  browse,

  /// "See another time": the map with its time slider, day steps and
  /// whole-sky view.
  time,
}

/// Explore. The tab opens simple: the few things worth looking for tonight
/// (`UpTonightCard`, "Show me" on whatever is up now), the live map, and one
/// row, "More of the sky" (`MoreSkyScreen`). The two jobs people come for are
/// one tap away without scrolling: the header's search button opens
/// [SkyMode.browse] with the keyboard up, and the Live line under the map
/// opens the time slider in place, moving this map through the night.
class SkyScreen extends ConsumerStatefulWidget {
  const SkyScreen({super.key, this.mode = SkyMode.simple, this.focusSearch = false});
  final SkyMode mode;

  /// [SkyMode.browse] opened from the search button: the field takes focus.
  final bool focusSearch;
  @override
  ConsumerState<SkyScreen> createState() => _SkyScreenState();
}

class _SkyScreenState extends ConsumerState<SkyScreen> {
  int _tab = 0;

  /// Find something's search: what's typed, and the field's own state.
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _list.dispose();
    super.dispose();
  }

  String? _selected;

  /// The round whole-sky map instead of the horizon view.
  bool _whole = false;

  /// The tab's time slider, opened from the Live line under the map.
  bool _timeOpen = false;

  final _list = ScrollController();
  final _timeKey = GlobalKey();

  /// The opened slider, scrolled up out from under the tab bar.
  void _revealTime() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _timeKey.currentContext?.findRenderObject() as RenderBox?;
        if (box == null || !_list.hasClients || !mounted) return;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        final over = bottom - (MediaQuery.sizeOf(context).height - tabBarClearance(context)) + 8;
        if (over > 0) {
          _list.animateTo((_list.offset + over).clamp(0.0, _list.position.maxScrollExtent),
              duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
        }
      });

  void _toggleTime() => setState(() {
        if (!_timeOpen) _revealTime();
        if (_timeOpen) {
          // Closing it puts the map back on now: a closed slider never hides
          // that the map shows another time.
          _anchor = null;
          _minutes = 0;
          _selected = null;
        }
        _timeOpen = !_timeOpen;
      });

  /// Where the map is in time: a fixed moment once you jump (day steps, a
  /// picked date, a famous night), otherwise now; plus up to 12 hours either
  /// way on the slider. No anchor and no slide = live.
  DateTime? _anchor;
  double _minutes = 0;

  /// A famous night being visited: the map stands where it happened.
  FamousNight? _night;

  /// What the camera view would show, from the last build.
  ({List<SkyThing> things, List<SkyTrack> tracks, DateTime? time, double lat, double lon})? _camera;

  void _openCamera({String? guideId}) {
    final c = _camera;
    if (c == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Set a location to see your sky.')));
      return;
    }
    openSkyCamera(context, things: c.things, tracks: c.tracks, time: c.time, lat: c.lat, lon: c.lon, guideId: guideId);
  }

  void _backToNow() => setState(() {
        _anchor = null;
        _minutes = 0;
        _night = null;
        _selected = null;
      });

  /// Whether a day step that way stays in reach: a week either side of now
  /// while the sky through history is hidden.
  bool _canStep(DateTime now, int days) {
    if (skyThroughHistory) return true;
    final to = (_anchor ?? now.toUtc()).add(Duration(days: days));
    return to.difference(now.toUtc()).abs() <= const Duration(days: FreePlan.historyDays, hours: 1);
  }

  /// A day either way, staying inside the map's years.
  void _step(DateTime now, int days) {
    final to = (_anchor ?? now.toUtc()).add(Duration(days: days));
    if (to.isBefore(skyTimeFirst) || to.isAfter(skyTimeLast)) return;
    if (!_canStep(now, days)) return;
    // Free goes a week either side of now (FreePlan.canVisit); past that is
    // LookUp+, asked for here because they chose to go further.
    if (!FreePlan.canVisit(to, DateTime.now(), isPlus: hasPlus(context))) {
      showPaywall(context, feature: PlusFeature.history);
      return;
    }
    setState(() => _anchor = to);
  }

  Future<void> _travel(DateTime at, double lon) async {
    final plus = hasPlus(context);
    final go = await showTimeTravelSheet(context, at: at, lonDeg: lon, isPlus: plus);
    if (go == null || !mounted) return;
    final n = go.night;
    final free = n != null ? FreePlan.canVisitFamous(n.id, isPlus: plus) : FreePlan.canVisit(go.utc, DateTime.now(), isPlus: plus);
    if (!free) {
      await showPaywall(context, feature: PlusFeature.history);
      return;
    }
    setState(() {
      _night = go.night;
      _minutes = 0;
      _anchor = go.utc;
      _selected = _focusId(go.night);
    });
  }

  /// The map id of what a famous night is about ("planet:jupiter", "moon",
  /// or "star:Thuban" for a star).
  static String? _focusId(FamousNight? n) {
    final f = n?.focus;
    if (f == null) return null;
    return f.contains(':') || f == SkyId.moon ? f : 'star:$f';
  }

  /// Tracks are worked out once per pass and place, not on every tick.
  final _tracks = <String, SkyTrack>{};

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value;
    final place = (settings?.placeName?.isNotEmpty ?? false) ? settings!.placeName! : 'Near you';
    final sky = ref.watch(tonightSkyProvider);
    final catalog = ref.watch(skyCatalogProvider).value;
    final now = ref.watch(minuteProvider).value ?? DateTime.now();
    final at = (_anchor ?? now.toUtc()).add(Duration(minutes: _minutes.round()));
    final offset = at.difference(now.toUtc());
    final later = _anchor != null || _minutes != 0;
    final mode = widget.mode;
    final full = mode != SkyMode.simple;
    final wholeToggle = CircleButton(
      tooltip: _whole ? 'Horizon view' : 'Whole sky',
      icon: _whole ? Icons.panorama_horizontal_rounded : Icons.blur_circular_rounded,
      onPressed: () => setState(() => _whole = !_whole),
    );
    final top = MediaQuery.paddingOf(context).top + (full ? 58 : AppHeader.height);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: full
          ? PageHeader(title: mode == SkyMode.time ? 'Another time' : 'Find something', trailing: mode == SkyMode.time ? wholeToggle : null)
          : AppHeader(
        title: const Text('Explore'),
        place: _night?.place ?? place,
        onPlaceTap: () => openPlaces(context),
        actions: [
          CircleButton(
            key: const Key('explore-search'),
            tooltip: 'Search the sky',
            icon: Icons.search_rounded,
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => const SkyScreen(mode: SkyMode.browse, focusSearch: true))),
          ),
          CircleButton(
            tooltip: 'Sky through your camera',
            icon: Icons.photo_camera_rounded,
            onPressed: _openCamera,
          ),
          const SettingsButton(),
        ],
      ),
      body: SkyBackdrop(
        stars: false,
        child: sky.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => LoadTrouble(what: 'The sky map didn\'t load.', onRetry: () => ref.invalidate(tonightSkyProvider)),
        data: (t) {
          if (t == null || settings?.latitude == null || catalog == null) {
            return Padding(
              padding: EdgeInsets.fromLTRB(24, top + 24, 24, 24),
              child: const Text('Set a location to see your sky.', style: TextStyle(color: LookUpColors.grey)),
            );
          }
          final night = _night;
          final lat = night?.lat ?? settings!.latitude!, lon = night?.lon ?? settings!.longitude!;
          final planets = [for (final p in t.planets) SkyThing.planet(p, lat, lon)];
          final moon = SkyThing.moon(t.moon, lat, lon);
          final cons = [for (final c in t.constellations) SkyThing.constellation(c, lat, lon, catalog)];
          final shows = [for (final s in t.showpieces) SkyThing.showpiece(s, lat, lon)];
          // A famous night about a star (Thuban at Giza) puts that star on the map.
          final focusStar = night?.focus == null ? null : catalog.stars.where((s) => s.name == night!.focus).firstOrNull;
          final stars = [if (focusStar != null) _starThing(focusStar, lat, lon)];
          // Ringed and named on the map while its sheet is open, then let go.
          Future<void> open(SkyThing x) async {
            setState(() => _selected = x.id);
            await showObjectSheet(context, x, at: later ? at : null, place: night == null ? null : (lat, lon));
            if (mounted && _selected == x.id) setState(() => _selected = _focusId(_night));
          }

          final events = ref.watch(homeProvider).value?.events ?? const <SkyEvent>[];
          // Passes are for here and near now; history has none.
          final tracks = [
            if (night == null && offset.inHours.abs() < 24)
              for (final e in upcomingPasses(events, at))
              _tracks.putIfAbsent('${e.id}@$lat,$lon', () => passTrack(e, lat, lon)),
          ];
          // While one is overhead, move its dot every second.
          final passing = !later && tracks.any((t) => t.liveAt(DateTime.now()));
          final trackTime = passing ? (ref.watch(clockProvider).value ?? DateTime.now()) : at;
          final skyThen = later
              ? skyWords(SkyConditions.at(at.toUtc(), lat, lon, weather: night == null ? ref.watch(weatherProvider).value : null))
              : null;
          void openPass(SkyEvent e) => showLookSheet(context, e);
          final mapped = [moon, ...planets, ...shows, ...stars];
          _camera = (things: mapped, tracks: tracks, time: later ? at : null, lat: lat, lon: lon);

          final list = switch (_tab) { 0 => planets, 1 => cons, _ => shows };
          if (!full) {
            return ListView(
              controller: _list,
              padding: EdgeInsets.fromLTRB(16, top + 8, 16, tabBarClearance(context)),
              children: [
                Rise(
                  index: 0,
                  child: UpTonightCard(
                    things: tonightsBest(moon: moon, planets: planets, showpieces: shows, constellations: cons, now: now),
                    now: now,
                    clouds: t.outlook == null ? null : outlookWords(t.outlook!),
                    onOpen: open,
                    onShow: (x) => _openCamera(guideId: x.id),
                  ),
                ),
                const SizedBox(height: 14),
                Rise(
                  index: 1,
                  child: SkyPanorama(
                    // Sized so the Live line (the way to another time) sits
                    // above the tab bar without scrolling, even at 375×667.
                    height: (MediaQuery.sizeOf(context).height - top - 8 - _upTonightH - 14 - _liveLineH - tabBarClearance(context))
                        .clamp(300.0, 532.0),
                    time: at,
                    lat: lat,
                    lon: lon,
                    catalog: catalog,
                    things: mapped,
                    selectedId: _selected,
                    onTap: open,
                    tracks: tracks,
                    trackTime: trackTime,
                    onTrackTap: openPass,
                    showFigures: settings?.skyFigures ?? true,
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _TimeChip(
                      open: _timeOpen,
                      live: !later,
                      words: later
                          ? '${fmtSkyMoment(at.toUtc(), lon)}${offset.inMinutes.abs() < 24 * 60 ? ' · ${_offsetWord(offset)}' : ''}'
                          : _timeOpen
                              ? fmtTime(now.toUtc())
                              : '${fmtTime(now.toUtc())} · tap anything to open it',
                      onTap: _toggleTime,
                    ),
                  ),
                ),
                if (_timeOpen)
                  _TimeTravel(
                    key: _timeKey,
                    minutes: _minutes,
                    onMinutes: (m) => setState(() => _minutes = m),
                    onStep: (d) => _step(now, d),
                    canBack: _canStep(now, -1),
                    canForward: _canStep(now, 1),
                    live: !later,
                    onBackToLive: later ? _backToNow : null,
                    onPickDate: null,
                    skyThen: skyThen,
                    at: at,
                    lon: lon,
                  ),
                const SizedBox(height: 16),
                GroupedList(indent: 64, children: [
                  ListRow(
                    key: const Key('more-of-the-sky'),
                    leading: const EventGlyph(icon: Icons.travel_explore_rounded, color: LookUpColors.blue),
                    title: 'More of the sky',
                    subtitle: 'Browse planets and constellations, the whole-sky map, tonight\'s clouds',
                    chevron: true,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MoreSkyScreen())),
                  ),
                ]),
              ],
            );
          }
          if (mode == SkyMode.browse) {
            final searching = _query.trim().isNotEmpty;
            // Everything is only worked out once they type.
            final pool = searching ? ref.watch(skySearchPoolProvider) : null;
            final hits = switch (pool?.value) {
              final p? => searchSky(
                  _query,
                  skySearchThings(moon: moon, planets: planets, pool: p, catalog: catalog, lat: lat, lon: lon),
                  name: (x) => x.name,
                  aliases: skyAliases,
                ),
              null => null,
            };
            final searchField = [
              SkySearchField(
                  controller: _search, autofocus: widget.focusSearch, onChanged: (q) => setState(() => _query = q)),
              if (!searching)
                SkySearchTry(
                  names: [
                    for (final x in tonightsBest(moon: moon, planets: planets, showpieces: shows, constellations: cons, now: now))
                      if (x.id != SkyId.moon) x.name,
                  ].take(3).toList(),
                  onPick: (n) => setState(() {
                    _search.text = n;
                    _query = n;
                  }),
                ),
              const SizedBox(height: 16),
            ];
            if (searching) {
              return ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(16, top + 12, 16, tabBarClearance(context)),
                children: [
                  ...searchField,
                  if (hits == null)
                    const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: CircularProgressIndicator()))
                  else
                    SkySearchResults(query: _query, hits: hits, onOpen: open),
                ],
              );
            }
            return ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(16, top + 12, 16, tabBarClearance(context)),
              children: [
                ...searchField,
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text('Tap anything to see when and where to look. A coloured dot means you can see it tonight; grey means not tonight.',
                      style: TextStyle(color: LookUpColors.grey, height: 1.4)),
                ),
                GroupedList(children: [_Row(moon, onTap: () => open(moon))]),
                const SizedBox(height: 16),
                SegmentedTabs(
                  labels: const ['Planets', 'Constellations', 'Showpieces'],
                  counts: [
                    planets.where((p) => p.seeable).length,
                    cons.where((c) => c.seeable).length,
                    shows.where((s) => s.seeable).length,
                  ],
                  index: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                    child: Text('Nothing well placed tonight.', style: TextStyle(color: LookUpColors.grey)),
                  )
                else
                  GroupedList(indent: 64, children: [for (final x in list) _Row(x, onTap: () => open(x))]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                  child: Text(
                    'Judged for a ${t.darkness.label.toLowerCase()} sky, tonight\'s forecast and the Moon. Change your sky in Settings. '
                    'Tap the heart on anything to follow it.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: LookUpColors.greyDim, fontSize: 12.5, height: 1.4),
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(16, top + 12, 16, tabBarClearance(context)),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text('Drag the slider under the map to move through tonight, or use its arrows to step a day at a time.',
                    style: TextStyle(color: LookUpColors.grey, height: 1.4)),
              ),
              Rise(
                index: 0,
                child: _whole
                    ? SkyDome(
                        time: at,
                        lat: lat,
                        lon: lon,
                        catalog: catalog,
                        things: mapped,
                        selectedId: _selected,
                        onTap: open,
                        tracks: tracks,
                        trackTime: trackTime,
                        onTrackTap: openPass,
                      )
                    : SkyPanorama(
                        // A famous night turns you to face what it's about.
                        key: ValueKey(night?.id),
                        initialFacing: mapped.where((x) => x.id == _focusId(night)).firstOrNull?.position(at).azimuthDeg,
                        time: at,
                        lat: lat,
                        lon: lon,
                        catalog: catalog,
                        things: mapped,
                        selectedId: _selected,
                        onTap: open,
                        tracks: tracks,
                        trackTime: trackTime,
                        onTrackTap: openPass,
                        showFigures: settings?.skyFigures ?? true,
                      ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    // One control for "now" and "live": it glows while the map
                    // is live, and a tap brings the map back from any other time.
                    _LiveButton(live: !later && night == null, onTap: _backToNow),
                    Flexible(
                      child: Text(
                          later
                              ? '  ${fmtSkyMoment(at.toUtc(), lon)}${offset.inMinutes.abs() < 24 * 60 ? ' · ${_offsetWord(offset)}' : ''}'
                              : '  ${fmtTime(now.toUtc())} · tap anything to open it',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: numeric(size: 13, color: LookUpColors.grey)),
                    ),
                  ]),
                ),
              ),
              if (night != null && at.difference(night.utc).inHours.abs() < 13) ...[
                const SizedBox(height: 10),
                GlassCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Kicker('${night.place} · ${fmtSkyMoment(night.utc, night.lon)}', color: LookUpColors.blue),
                    const SizedBox(height: 6),
                    Text(night.title, style: display(20, weight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(night.blurb, style: const TextStyle(color: LookUpColors.grey, height: 1.45)),
                  ]),
                ),
              ],
              _TimeTravel(
                minutes: _minutes,
                onMinutes: (m) => setState(() => _minutes = m),
                onStep: (d) => _step(now, d),
                canBack: _canStep(now, -1),
                canForward: _canStep(now, 1),
                live: !later && night == null,
                onPickDate: skyThroughHistory ? () => _travel(at, lon) : null,
                skyThen: skyThen,
                at: at,
                lon: lon,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: Text(
                  _whole
                      ? 'You\'re in the middle, looking straight up; the edge is the horizon all around you. '
                          'Hold it overhead with N to the north and it matches the real sky.'
                      : 'What you\'d see standing outside. The ground is at the bottom; higher up the screen is higher in the sky.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: LookUpColors.greyDim, fontSize: 12.5, height: 1.4),
                ),
              ),
            ],
          );
        },
        ),
      ),
    );
  }
}

/// Room kept on the tab for the closed "Up tonight" card and the Live line
/// under the map, when sizing the map to the screen.
const _upTonightH = 84.0, _liveLineH = 46.0;

/// "in 45 min", "in 7 h 30 min", "3 h ago".
String _offsetWord(Duration d) {
  final total = d.inMinutes.abs(), h = total ~/ 60, m = total % 60;
  final span = h == 0 ? '$m min' : (m == 0 ? '$h h' : '$h h $m min');
  return d.isNegative ? '$span ago' : 'in $span';
}

/// A star on the map as a [SkyThing] (for famous nights about one).
SkyThing _starThing(Star star, double lat, double lon) => SkyThing.star(star, lat, lon);

/// The sky through history ("Any night", the famous nights, and Day steps
/// past a week) is hidden for now: it isn't what people come for. The maths
/// and its tests stay (`domain/sky/history.dart`, `history_test.dart`);
/// set this to bring it back, with its LookUp+ gate.
const skyThroughHistory = false;

/// "Live" and "Now" in one: green and glowing while the map shows the sky
/// right now; at any other time it's a button that returns the map to it.
class _LiveButton extends StatelessWidget {
  const _LiveButton({required this.live, required this.onTap});
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: !live,
      label: live ? 'Live' : 'Back to live sky',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('sky-live'),
        borderRadius: BorderRadius.circular(14),
        onTap: live ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Kicker('Live', color: live ? LookUpColors.good : LookUpColors.blue, live: live),
            if (!live) ...[
              const SizedBox(width: 3),
              const Icon(Icons.my_location_rounded, size: 14, color: LookUpColors.blue),
            ],
          ]),
        ),
      ),
    );
  }
}

/// The tab's Live line as a button: "● Live 9:44 PM ⌃" opens the time
/// slider under the map, and once you've moved it says the time the map
/// shows. A chevron says it opens; it closes back to live.
class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.open, required this.live, required this.words, required this.onTap});
  final bool open, live;
  final String words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: open ? 'Close the time slider, back to live' : 'See another time. Now: $words',
      excludeSemantics: true,
      child: Material(
        color: LookUpColors.blue.withValues(alpha: open ? 0.14 : 0.07),
        shape: StadiumBorder(side: BorderSide(color: LookUpColors.blue.withValues(alpha: open ? 0.45 : 0.25))),
        child: InkWell(
          key: const Key('sky-time-chip'),
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Kicker('Live', color: live ? LookUpColors.good : LookUpColors.blue, live: live),
              Flexible(
                child: Text('  $words',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: numeric(size: 13, color: LookUpColors.grey)),
              ),
              const SizedBox(width: 4),
              Icon(open ? Icons.expand_more_rounded : Icons.expand_less_rounded, size: 18, color: LookUpColors.blue),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Move the map through time: the slider for tonight ("cloudy now, but
/// clear at 3 AM: will Saturn be up then?"), a day at a time either way, or
/// any night, famous ones included. Says the
/// forecast sky when there is one.
class _TimeTravel extends StatelessWidget {
  const _TimeTravel({
    super.key,
    required this.minutes,
    required this.onMinutes,
    required this.onStep,
    required this.live,
    required this.onPickDate,
    this.onBackToLive,
    this.canBack = true,
    this.canForward = true,
    required this.at,
    required this.lon,
    this.skyThen,
  });
  final double minutes;
  final ValueChanged<double> onMinutes;
  final ValueChanged<int> onStep;
  final bool live;
  /// Null hides "Any night" (while the sky through history is hidden).
  final VoidCallback? onPickDate;

  /// "Back to live" under the slider, on the tab (where there's no Live
  /// button beside the time); null hides it.
  final VoidCallback? onBackToLive;
  final bool canBack, canForward;
  final DateTime at;
  final double lon;
  final String? skyThen;

  static const span = 720.0; // 12 h either way

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    final when = fmtSkyMoment(at.toUtc(), lon);
    // Measured against JPL: the Moon drifts past half a degree before here.
    final rough = at.toUtc().isBefore(_roughBefore);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // A day back, the slider, a day forward: one row.
        Row(children: [
          IconButton(
            key: const Key('day-back'),
            tooltip: 'A day earlier',
            visualDensity: VisualDensity.compact,
            onPressed: canBack ? () => onStep(-1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Slider(
              value: minutes,
              min: -span,
              max: span,
              divisions: (2 * span / 15).round(),
              label: live ? 'Now' : when,
              semanticFormatterCallback: (_) => live ? 'Now' : 'At $when',
              onChanged: onMinutes,
            ),
          ),
          IconButton(
            key: const Key('day-forward'),
            tooltip: 'A day later',
            visualDensity: VisualDensity.compact,
            onPressed: canForward ? () => onStep(1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ]),
        if (onBackToLive != null)
          Center(
            child: TextButton.icon(
              key: const Key('sky-back-to-live'),
              onPressed: onBackToLive,
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('Back to live', style: small),
            ),
          ),
        if (onPickDate != null)
          Center(
            child: TextButton.icon(
              onPressed: onPickDate,
              icon: const Icon(Icons.history_edu_rounded, size: 18),
              label: const Text('Any night', style: small),
            ),
          ),
        Text(
          [
            skyThen == null
                ? (onPickDate == null
                    ? 'Slide through tonight, or step a day at a time, up to a week either way.'
                    : 'Slide through tonight, or go to any night.')
                : 'Sky at $when: ${skyThen!.toLowerCase()}. Tap anything to see if you could spot it then.',
            if (rough) 'This long ago the Moon can be a degree or two out; the stars and planets hold.',
          ].join(' '),
          textAlign: TextAlign.center,
          style: TextStyle(color: skyThen == null ? LookUpColors.greyDim : LookUpColors.grey, fontSize: 12.5, height: 1.4),
        ),
      ]),
    );
  }
}

final _roughBefore = utcFromJulianDay(julianDay(-999, 1, 1));

class _Row extends StatelessWidget {
  const _Row(this.x, {required this.onTap});
  final SkyThing x;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = x.sighting?.verdict;
    return ListRow(
      leading: thingGlyph(x),
      title: x.name,
      titleColor: x.seeable ? LookUpColors.white : LookUpColors.grey,
      subtitle: x.id == 'moon' ? x.kind : x.status,
      subtitleLines: 1,
      onTap: onTap,
      chevron: true,
      trailing: v != null && x.whyNot == null
          ? Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: verdictColor(v)))
          : null,
    );
  }
}
