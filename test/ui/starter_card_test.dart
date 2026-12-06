import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/data/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:lookup/domain/log/sighting.dart';
import 'package:lookup/domain/log/sky_log.dart';
import 'package:lookup/domain/models/settings.dart';
import 'package:lookup/domain/models/sky_event.dart';
import 'package:lookup/domain/plan/night_plan.dart';
import 'package:lookup/domain/sky/astro.dart';
import 'package:lookup/domain/sky/catalog.dart';
import 'package:lookup/domain/sky/tonight.dart';
import 'package:lookup/domain/sky/visibility.dart';
import 'package:lookup/state/plan_state.dart';
import 'package:lookup/state/providers.dart';
import 'package:lookup/state/sky_state.dart';
import 'package:lookup/ui/kit/kit.dart';
import 'package:lookup/ui/log_screen.dart';
import 'package:lookup/ui/starter_card.dart';
import 'package:lookup/ui/theme.dart';

final _now = DateTime.now().toUtc();

class _Settings extends SettingsNotifier {
  @override
  Future<LookUpSettings> build() async => const LookUpSettings(latitude: 36.17, longitude: -86.78, onboarded: true);
}

class _Home extends HomeNotifier {
  @override
  Future<HomeData> build() async => HomeData(
    events: [
      SkyEvent(
        id: 'iss:a',
        type: SkyEventType.iss,
        start: _now.add(const Duration(days: 1)),
        peak: _now.add(const Duration(days: 1, minutes: 2)),
        end: _now.add(const Duration(days: 1, minutes: 4)),
        peakElevationDeg: 60,
        riseAzimuthDeg: 247,
        peakAzimuthDeg: 180,
        setAzimuthDeg: 100,
      ),
    ],
    aurora: null,
    lastRefresh: _now,
    errors: const [],
  );
  @override
  Future<void> refresh({bool force = false, bool quick = false}) async {}
}

final _night = NightPlan(
  window: null,
  outlook: null,
  planets: [
    PlanetTonight(
      planet: Planet.jupiter,
      magnitude: -2.5,
      elongationDeg: 120,
      evening: true,
      sighting: SkySighting(best: _now.add(const Duration(hours: 3)), altDeg: 50, azDeg: 135, verdict: Seeability.great),
    ),
  ],
  moon: const MoonTonight(phase: MoonPhase.newMoon, illumination: 0, waxing: true),
  constellations: const [],
  showpieces: [
    ShowpieceTonight(
      showpieces.firstWhere((s) => s.id == 'm45'),
      SkySighting(best: _now.add(const Duration(hours: 4)), altDeg: 60, azDeg: 90, verdict: Seeability.good),
    ),
  ],
  darkness: SkyDarkness.suburbs,
);

Future<void> _mount(WidgetTester t, List<Sighting> log, {Widget? home, LocalStore? store}) async {
  t.view.physicalSize = const Size(1179, 3000);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWith(_Settings.new),
        homeProvider.overrideWith(_Home.new),
        skyLogProvider.overrideWith((_) async => SkyLog.from(log)),
        nightsAheadProvider.overrideWith((_) async => [_night]),
        tonightSkyProvider.overrideWith((_) async => _night),
        skyCatalogProvider.overrideWith((_) async => SkyCatalog(stars: const [], constellations: const [])),
        alertsEnabledProvider.overrideWith((_) async => true),
        if (store != null) storeProvider.overrideWithValue(store),
      ],
      child: MaterialApp(
        theme: buildLookUpTheme(),
        home: home ?? const Scaffold(body: Column(children: [StarterSkyCard()])),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 200));
}

void main() {
  // An empty Log is where a new user asks "what now?": the three sights answer it.
  testWidgets('the Log leads with the three sights while there is nothing caught', (t) async {
    await _mount(t, const [], home: const LogScreen());
    expect(find.text('Three sights to start with'), findsOneWidget);
    expect(find.textContaining('Nothing caught yet'), findsOneWidget);
    expect(t.getTopLeft(find.text('Three sights to start with')).dy,
        lessThan(t.getTopLeft(find.textContaining('Nothing caught yet')).dy));
    // And under Seen, every kind of sight is listed, greyed until it's caught.
    expect(find.text('0 of 24 kinds of sight', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const Key('checklist-moon'), skipOffstage: false), findsOneWidget);
    expect(t.widget<Opacity>(find.byKey(const Key('checklist-moon'), skipOffstage: false)).opacity, lessThan(1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('Seen: the pictures first, then the kinds caught, then what\'s still to catch, soonest first', (t) async {
    await _mount(t, [
      for (var i = 0; i < 8; i++)
        Sighting(eventId: 'iss:$i', seen: true, at: _now.subtract(Duration(days: 20 - i)), type: SkyEventType.iss),
      Sighting(eventId: 'obj:planet:saturn', seen: true, at: _now.subtract(const Duration(days: 1)), type: SkyEventType.skyObject),
    ], home: const LogScreen());
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final pictures = find.byKey(const Key('catch-wall'), skipOffstage: false);
    double y(Finder f) => t.getTopLeft(f).dy;
    // Pictures before the list of kinds, and only the newest six until asked.
    expect(y(pictures), lessThan(y(find.text('2 of 24 kinds of sight', skipOffstage: false))));
    expect(find.descendant(of: pictures, matching: find.byType(Pressable), skipOffstage: false), findsNWidgets(6));
    // Caught kinds, latest catch first, then what's still to catch.
    final caught = find.byKey(const Key('kinds-caught'), skipOffstage: false);
    expect(y(find.byKey(const Key('checklist-planet:saturn'), skipOffstage: false)),
        lessThanOrEqualTo(y(find.byKey(const Key('checklist-iss'), skipOffstage: false))));
    expect(find.ancestor(of: find.text('×8', skipOffstage: false), matching: find.byKey(const Key('checklist-iss'), skipOffstage: false)),
        findsOneWidget);
    final toCatch = find.byKey(const Key('kinds-to-catch'), skipOffstage: false);
    expect(y(caught), lessThan(y(toCatch)));
    // Jupiter is up tonight, so it leads what's still to catch.
    final jupiter = find.byKey(const Key('checklist-planet:jupiter'), skipOffstage: false);
    expect(find.ancestor(of: jupiter, matching: toCatch), findsOneWidget);
    expect(find.ancestor(of: find.text('Tonight', skipOffstage: false), matching: jupiter), findsOneWidget);
    expect(find.byKey(const Key('checklist-solarEclipse'), skipOffstage: false), findsNothing, reason: 'folded away');
    await t.scrollUntilVisible(find.text('Show the other 18'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Show the other 18'), findsOneWidget);
    // Every picture is one tap away: spread the pile, then see them all.
    await t.ensureVisible(find.byKey(const Key('catch-stack')));
    await t.tap(find.byKey(const Key('catch-stack')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('log-all-catches')));
    await t.tap(find.byKey(const Key('log-all-catches')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: find.byKey(const Key('catch-wall'), skipOffstage: false), matching: find.byType(Pressable), skipOffstage: false),
        findsNWidgets(9));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('Your catches start as a pile that a tap spreads into a grid, and Stack gathers back', (t) async {
    await _mount(t, [
      for (var i = 0; i < 8; i++)
        Sighting(eventId: 'iss:$i', seen: true, at: _now.subtract(Duration(days: 20 - i)), type: SkyEventType.iss),
    ], home: const LogScreen());
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    Finder card(int i) => find.byKey(Key('catch-iss:${7 - i}'), skipOffstage: false);
    // Piled: every card sits about the same middle, the newest on top, and
    // a tap on any of them spreads them rather than opening one.
    final piled = t.getCenter(card(0));
    for (var i = 1; i < 6; i++) {
      expect((t.getCenter(card(i)) - piled).distance, lessThan(30), reason: 'card $i is in the pile');
    }
    expect(find.text('Tap to spread them out', skipOffstage: false), findsOneWidget);
    expect(find.text('8 caught', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const Key('log-all-catches'), skipOffstage: false), findsNothing);
    await t.ensureVisible(find.byKey(const Key('catch-stack')));
    await t.tap(find.byKey(const Key('catch-stack')));
    // Mid-flight the first card has set off before the last.
    await t.pump(const Duration(milliseconds: 200));
    final first = (t.getCenter(card(0)) - piled).distance, last = (t.getCenter(card(5)) - piled).distance;
    expect(first, greaterThan(last));
    await t.pumpAndSettle();
    // Spread: two rows of three, in order, nothing open yet.
    final a = t.getTopLeft(card(0)), b = t.getTopLeft(card(1)), d = t.getTopLeft(card(3));
    expect(b.dx, greaterThan(a.dx));
    expect(b.dy, closeTo(a.dy, 1));
    expect(d.dy, greaterThan(a.dy + 50));
    expect(d.dx, closeTo(a.dx, 1));
    expect(find.byKey(const Key('catch-stack')), findsNothing);
    expect(find.byKey(const Key('log-all-catches')), findsOneWidget);
    // Stack gathers them back.
    await t.tap(find.byKey(const Key('log-stack')));
    await t.pumpAndSettle();
    expect((t.getCenter(card(5)) - t.getCenter(card(0))).distance, lessThan(30));
    expect(find.byKey(const Key('catch-stack')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('with Reduce Motion the pile spreads without the flight', (t) async {
    await _mount(t, [
      for (var i = 0; i < 4; i++)
        Sighting(eventId: 'iss:$i', seen: true, at: _now.subtract(Duration(days: 20 - i)), type: SkyEventType.iss),
    ], home: const MediaQuery(data: MediaQueryData(disableAnimations: true), child: LogScreen()));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.ensureVisible(find.byKey(const Key('catch-stack')));
    await t.tap(find.byKey(const Key('catch-stack')));
    await t.pump();
    await t.pump();
    final a = t.getTopLeft(find.byKey(const Key('catch-iss:3'))), b = t.getTopLeft(find.byKey(const Key('catch-iss:2')));
    expect(b.dy, closeTo(a.dy, 1));
    expect(b.dx - a.dx, greaterThan(50));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('a catch can be removed from its sheet, after saying what goes with it', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final store = LocalStore(SharedPreferencesAsync());
    final catchAt = _now.subtract(const Duration(days: 2));
    await t.runAsync(() => store.addFeedback(SeenFeedback(eventId: 'iss:1', seen: true, at: catchAt, type: SkyEventType.iss)));
    await _mount(t, [Sighting(eventId: 'iss:1', seen: true, at: catchAt, type: SkyEventType.iss)], home: const LogScreen(), store: store);
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.ensureVisible(find.byKey(const Key('catch-iss:1')));
    await t.tap(find.byKey(const Key('catch-iss:1')));
    await t.pumpAndSettle();
    // Asked first, never removed on one tap.
    await t.ensureVisible(find.byKey(const Key('remove-catch')));
    await t.tap(find.byKey(const Key('remove-catch')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(find.text('Remove this catch?'), findsOneWidget);
    expect(find.text('Its picture stays in your Photos, in the LookUp album.'), findsOneWidget);
    expect(find.text('Station spotter comes off.'), findsOneWidget);
    // Keep it puts things back as they were.
    await t.tap(find.byKey(const Key('remove-catch-keep')));
    await t.pumpAndSettle();
    expect(find.text('Remove this catch?'), findsNothing);
    expect((await t.runAsync(store.loadFeedback))!, hasLength(1));
    // Remove takes it out, closes the sheet and says so.
    await t.tap(find.byKey(const Key('remove-catch')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('remove-catch-yes')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect((await t.runAsync(store.loadFeedback))!, isEmpty);
    expect(await t.runAsync(store.removedCatches), {'iss:1'});
    expect(find.text('Removed from your Log.'), findsOneWidget);
    expect(find.byKey(const Key('remove-catch-confirm')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a new user gets three things to find, with tonight\'s flagged', (t) async {
    await _mount(t, const []);
    expect(find.text('Three sights to start with'), findsOneWidget);
    expect(find.text('ISS flyover'), findsOneWidget);
    expect(find.text('Jupiter'), findsOneWidget);
    expect(find.text('The Pleiades'), findsOneWidget);
    expect(find.text('Tonight'), findsNWidgets(2)); // Jupiter and the Pleiades are tonight
  });

  testWidgets('ticks off what is seen', (t) async {
    await _mount(t, [Sighting(eventId: 'iss:old', seen: true, at: _now.subtract(const Duration(days: 3)), type: SkyEventType.iss)]);
    expect(find.text('One down, two to go'), findsOneWidget);
    expect(find.text('Seen'), findsOneWidget);
  });

  testWidgets('gone once all three are seen', (t) async {
    await _mount(t, [
      Sighting(eventId: 'iss:old', seen: true, at: _now.subtract(const Duration(days: 3)), type: SkyEventType.iss),
      Sighting(eventId: 'obj:planet:jupiter', seen: true, at: _now.subtract(const Duration(days: 2))),
      Sighting(eventId: 'obj:m45', seen: true, at: _now.subtract(const Duration(days: 1))),
    ]);
    expect(find.byType(Card), findsNothing);
    expect(find.text('Your first three'), findsNothing);
  });
}
