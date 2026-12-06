import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/log/sighting.dart';
import 'package:lookup/domain/log/sky_log.dart';
import 'package:lookup/domain/models/settings.dart';
import 'package:lookup/domain/models/sky_event.dart';
import 'package:lookup/services/plus_service.dart';
import 'package:lookup/state/providers.dart';
import 'package:lookup/ui/caught_it_screen.dart';
import 'package:lookup/ui/paywall_sheet.dart';
import 'package:lookup/ui/theme.dart';

final _now = DateTime.now().toUtc();

SkyEvent _ev(String id, SkyEventType type, Duration fromNow) => SkyEvent(
  id: id,
  type: type,
  start: _now.add(fromNow),
  peak: _now.add(fromNow + const Duration(minutes: 2)),
  end: _now.add(fromNow + const Duration(minutes: 4)),
  peakElevationDeg: 55,
  riseAzimuthDeg: 300,
  peakAzimuthDeg: 20,
  setAzimuthDeg: 110,
);

final _seen = _ev('iss:seen', SkyEventType.iss, const Duration(hours: -1));
final _events = [
  _ev('iss:next', SkyEventType.iss, const Duration(days: 2)),
  _ev('tiangong:a', SkyEventType.tiangong, const Duration(days: 1)),
];

class _Settings extends SettingsNotifier {
  _Settings(this.isPlus);
  final bool isPlus;
  @override
  Future<LookUpSettings> build() async => LookUpSettings(onboarded: true, isPlus: isPlus);
}

class _Home extends HomeNotifier {
  @override
  Future<HomeData> build() async => HomeData(events: _events, aurora: null, lastRefresh: _now, errors: const []);
  @override
  Future<void> refresh({bool force = false, bool quick = false}) async {}
}

class _FakePlus implements PlusService {
  @override
  Stream<String> get errors => const Stream.empty();
  @override
  Future<List<PlusOffer>> offers() async => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _mount(WidgetTester t, {required bool isPlus, bool pinnable = false, int earlier = 0, bool twoTonight = false}) async {
  t.view.physicalSize = const Size(1179, 4000);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final log = SkyLog.from([
    for (var i = 0; i < earlier; i++)
      Sighting(eventId: 'iss:old$i', seen: true, at: _now.subtract(Duration(days: i + 1)), type: SkyEventType.iss),
    // A different thing a minute before: the Double night secret.
    if (twoTonight) Sighting(eventId: 'iss:earlier', seen: true, at: _now.subtract(const Duration(minutes: 1)), type: SkyEventType.iss),
    Sighting(eventId: _seen.id, seen: true, at: _now, type: SkyEventType.iss),
  ]);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(isPlus)),
        homeProvider.overrideWith(_Home.new),
        skyLogProvider.overrideWith((_) async => log),
        alertsEnabledProvider.overrideWith((_) async => true),
        plusServiceProvider.overrideWithValue(_FakePlus()),
        widgetPinnableProvider.overrideWith((_) async => pinnable),
      ],
      child: MaterialApp(
        theme: buildLookUpTheme(),
        home: CaughtItScreen(event: _seen, animate: false),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 100));
  await t.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('free: celebrates, shows the badge and next sight, and offers Plus for a real dated sight', (t) async {
    await _mount(t, isPlus: false);
    expect(find.text('You caught it.'), findsOneWidget);
    expect(find.text('Your first sighting'), findsOneWidget);
    expect(find.text('First light'), findsOneWidget);
    expect(find.text('Next over you'), findsOneWidget);
    expect(find.text('Share it'), findsOneWidget);
    expect(find.text('Tiangong flyover'), findsOneWidget);

    // On a longer screen the button starts under the pinned bar (seen in US Central time), so scroll to it first.
    await t.ensureVisible(find.text('Get the tap with LookUp+'));
    await t.pump();
    await t.tap(find.text('Get the tap with LookUp+'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(PaywallSheet), findsOneWidget);
  });

  testWidgets('Plus: nothing is sold, and next is the soonest sight', (t) async {
    await _mount(t, isPlus: true);
    expect(find.text('You caught it.'), findsOneWidget);
    expect(find.text('Get the tap with LookUp+'), findsNothing);
    expect(find.text('Tiangong flyover'), findsOneWidget); // now the "next" card
  });

  testWidgets('first sighting, where the launcher can pin it: offers the home-screen widget', (t) async {
    await _mount(t, isPlus: true, pinnable: true);
    expect(find.text('Keep the next one in view'), findsOneWidget);
  });

  testWidgets('no widget card after later sightings, or where it can\'t be pinned', (t) async {
    await _mount(t, isPlus: true, pinnable: true, earlier: 2);
    expect(find.text('Keep the next one in view'), findsNothing);
    await _mount(t, isPlus: true, pinnable: false);
    expect(find.text('Keep the next one in view'), findsNothing);
  });

  testWidgets('a secret patch comes under cloud with its riddle, and a tap parts the clouds', (t) async {
    await _mount(t, isPlus: true, twoTonight: true);
    final card = find.byKey(const Key('secret-found'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Two things, one night.')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Double night')), findsNothing, reason: 'the name waits under the clouds');
    expect(find.byKey(const Key('unlocked-double-night')), findsNothing);

    await t.ensureVisible(find.byKey(const Key('secret-clouds-double-night')));
    await t.pump();
    await t.tap(find.byKey(const Key('secret-clouds-double-night')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('unlocked-double-night')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Double night')), findsOneWidget);
    expect(find.text('Rub the clouds away'), findsNothing);
  });
}
