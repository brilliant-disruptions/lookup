import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/models/settings.dart';
import 'package:lookup/domain/models/sky_event.dart';
import 'package:lookup/state/providers.dart';
import 'package:lookup/ui/kit/kit.dart' show eventStyle;
import 'package:lookup/ui/theme.dart';
import 'package:lookup/ui/upcoming_screen.dart';

class _Settings extends SettingsNotifier {
  @override
  Future<LookUpSettings> build() async =>
      const LookUpSettings(latitude: 36.17, longitude: -86.78, placeName: 'Nashville', onboarded: true);
}

final _now = DateTime.now().toUtc();

/// The next 9 PM local that's still ahead, so every sight below sits on
/// one known night whatever time the test runs.
final _base = () {
  final l = DateTime.now();
  final today9 = DateTime(l.year, l.month, l.day, 21);
  return (l.isBefore(today9.subtract(const Duration(hours: 1))) ? today9 : DateTime(l.year, l.month, l.day + 1, 21)).toUtc();
}();

SkyEvent _ev(String id, SkyEventType type, Duration from, [Map<String, Object?> details = const {}]) => SkyEvent(
      id: id,
      type: type,
      start: _base.add(from),
      peak: _base.add(from + const Duration(minutes: 2)),
      end: _base.add(from + const Duration(minutes: 5)),
      peakElevationDeg: 50,
      riseAzimuthDeg: 250,
      peakAzimuthDeg: 180,
      setAzimuthDeg: 90,
      details: details,
    );

class _Home extends HomeNotifier {
  _Home({this.satellitesMissing = false});
  final bool satellitesMissing;

  @override
  Future<HomeData> build() async => HomeData(
        events: [
          _ev('iss:a', SkyEventType.iss, Duration.zero, const {'brightness': 'brighter than any star'}),
          _ev('transit:a', SkyEventType.issTransit, const Duration(minutes: 30), const {'body': 'Moon'}),
          _ev('starlink:a', SkyEventType.starlinkTrain, const Duration(days: 2), const {'label': 'Starlink train', 'count': 24}),
          _ev('tiangong:a', SkyEventType.tiangong, const Duration(days: 3)),
          _ev('pair:a', SkyEventType.planetPairing, const Duration(days: 4),
              const {'bodies': ['Venus', 'the Moon'], 'label': 'Venus and the Moon'}),
          // Nine nights out: next week's page.
          _ev('iss:far', SkyEventType.iss, const Duration(days: 9)),
        ],
        // Went over three nights ago: last week, above tonight.
        recent: [_ev('iss:old', SkyEventType.iss, const Duration(days: -3))],
        aurora: null,
        lastRefresh: _now,
        errors: const [],
        satellitesMissing: satellitesMissing,
      );
  @override
  Future<void> refresh({bool force = false, bool quick = false}) async {}
}

void main() {
  Future<void> pump(WidgetTester t, {bool satellitesMissing = false}) async {
    t.view.physicalSize = const Size(1179, 2556);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        settingsProvider.overrideWith(_Settings.new),
        homeProvider.overrideWith(() => _Home(satellitesMissing: satellitesMissing)),
        clockProvider.overrideWith((_) => Stream.value(DateTime.now())),
      ],
      child: MaterialApp(theme: buildLookUpTheme(), home: const UpcomingScreen()),
    ));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  // A week with no flyovers must say why when it's our missing data, not
  // an empty sky, and stay quiet when the data is there.
  testWidgets('says satellite passes are on their way only while orbit data is missing', (t) async {
    const note = 'Satellite passes will appear once we can reach the tracking data.';
    await pump(t, satellitesMissing: true);
    expect(find.text(note), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await pump(t);
    expect(find.text(note), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('opens on This week, with the weeks either side an arrow away, even on a small phone', (t) async {
    t.view.physicalSize = const Size(375 * 2, 667 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await pump(t);
    expect(find.byKey(const Key('week-list-0')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('week-title'))).data, 'This week');
    expect(t.widget<IconButton>(find.byKey(const Key('week-prev'))).onPressed, isNotNull, reason: 'last week');
    expect(t.widget<IconButton>(find.byKey(const Key('week-next'))).onPressed, isNotNull, reason: 'next week');
    expect(t.getRect(find.byKey(const Key('week-title'))).bottom, lessThan(t.getRect(find.byKey(const Key('week-list-0'))).top + 1));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  // The whole week at a glance, as before: every day's hours fit the width
  // (empty ones cut out), so nothing has to be swiped into view.
  testWidgets('the whole week fits on a small phone, and its hours never scroll sideways', (t) async {
    t.view.physicalSize = const Size(375 * 2, 667 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await pump(t);
    final list = t.getRect(find.byKey(const Key('week-list-0')));
    final days = find.byWidgetPredicate((w) => w is RichText && RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun) \d+$').hasMatch(w.text.toPlainText()));
    final shown = days.evaluate().where((e) {
      final r = t.getRect(find.byWidget(e.widget));
      return r.top >= list.top - 1 && r.bottom <= list.bottom + 1;
    });
    expect(shown.length, greaterThanOrEqualTo(7), reason: 'a week of days in view without scrolling');
    // Sideways turns the week; within a week nothing does.
    final sideways = find.descendant(
        of: find.byKey(const Key('week-list-0')),
        matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right));
    expect(sideways, findsNothing, reason: 'no swiping the hours');
    // Every sight is on screen, inside its bar.
    for (final name in ['ISS', 'Starlink', 'Tiangong']) {
      final r = t.getRect(find.text(name).first);
      expect(r.right, lessThanOrEqualTo(375), reason: name);
      expect(r.left, greaterThanOrEqualTo(0), reason: name);
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  // Where today is up to, like a calendar's red line: only on today's bar.
  testWidgets('today\'s bar has a "now" line, and no other day does', (t) async {
    t.view.physicalSize = const Size(375 * 2, 667 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await pump(t);
    expect(find.byKey(const Key('week-now')), findsOneWidget);
    final line = t.getRect(find.byKey(const Key('week-now')));
    expect(line.left, greaterThanOrEqualTo(0));
    expect(line.right, lessThanOrEqualTo(375), reason: 'inside the bar, no sideways scroll');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('at a glance, each marker says what it is: which satellite, which planets', (t) async {
    await pump(t);
    for (final name in ['ISS', 'ISS × Moon', 'Starlink', 'Tiangong', 'Venus · Moon']) {
        expect(find.text(name), findsAtLeastNWidgets(1), reason: name);
    }
    expect(eventStyle(SkyEventType.tiangong).color, isNot(eventStyle(SkyEventType.iss).color));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('at a glance: this week, opened on tonight, the first sight picked, tap another', (t) async {
    await pump(t);
    expect(find.text('Calendar'), findsNothing, reason: 'one view now, no calendar');
    expect(find.text('This week'), findsOneWidget);
    // Each night a bar; the first sight still to come is shown below.
    expect(find.bySemanticsLabel(RegExp(r'^(Tonight|This morning|Tomorrow|[A-Z][a-z]+day)')), findsWidgets);
    expect(find.text('ISS flyover'), findsOneWidget);
    await t.ensureVisible(find.bySemanticsLabel(RegExp(r'^Starlink train, ')));
    await t.pump();

    await t.tap(find.bySemanticsLabel(RegExp(r'^Starlink train, ')));
    await t.pump();
    expect(find.text('Starlink train'), findsOneWidget);
    expect(find.text('Alert with LookUp+'), findsOneWidget);
    expect(find.textContaining('°'), findsNothing);
    // The tools are at the end of the list.
    await t.scrollUntilVisible(find.text('Plan a night'), 300,
        scrollable: find.descendant(of: find.byKey(const Key('week-list-0')), matching: find.byType(Scrollable)).first);
    expect(find.text('Plan a night'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  Future<void> turn(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('last week is a page back: faded, with what went over', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('week-prev')));
    await turn(t);
    expect(t.widget<Text>(find.byKey(const Key('week-title'))).data, 'Last week');
    expect(t.widget<IconButton>(find.byKey(const Key('week-prev'))).onPressed, isNull, reason: 'nothing further back');
    final old = find.bySemanticsLabel(RegExp(r'^ISS flyover, '));
    expect(old, findsWidgets);
    await t.ensureVisible(old.first);
    await t.pump();
    await t.tap(old.first);
    await t.pump();
    expect(find.text('Visible if it was clear'), findsOneWidget, reason: 'how it went, not what to do');
    // And back to what's coming.
    await t.tap(find.byKey(const Key('week-next')));
    await turn(t);
    expect(t.widget<Text>(find.byKey(const Key('week-title'))).data, 'This week');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('week over week: the arrow or a swipe goes on to the weeks ahead, as far as anything is worked out', (t) async {
    await pump(t);
    // A swipe sideways turns to next week, and its first sight is the one shown.
    await t.fling(find.byKey(const Key('week-pages')), const Offset(-300, 0), 1200);
    await turn(t);
    await t.pump(const Duration(milliseconds: 400));
    expect(t.widget<Text>(find.byKey(const Key('week-title'))).data, 'Next week');
    expect(find.byKey(const Key('week-list-1')), findsOneWidget);
    expect(find.text('ISS flyover'), findsOneWidget, reason: 'the pass nine nights out');
    expect(find.textContaining('This far out'), findsOneWidget, reason: 'says why a far week looks thin');
    // Nothing is worked out past it, so there is no week after.
    expect(t.widget<IconButton>(find.byKey(const Key('week-next'))).onPressed, isNull);
    // The arrow goes back.
    await t.tap(find.byKey(const Key('week-prev')));
    await turn(t);
    expect(t.widget<Text>(find.byKey(const Key('week-title'))).data, 'This week');
    expect(find.textContaining('This far out'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
