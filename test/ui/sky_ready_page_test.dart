import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/models/settings.dart';
import 'package:lookup/domain/models/sky_event.dart';
import 'package:lookup/domain/onboarding/sky_ready.dart';
import 'package:lookup/domain/sky/visibility.dart';
import 'package:lookup/ui/onboarding/sky_ready_page.dart';
import 'package:lookup/ui/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

SkyEvent ev(String id, SkyEventType type, DateTime start) => SkyEvent(
      id: id,
      type: type,
      start: start,
      peak: start.add(const Duration(minutes: 2)),
      end: start.add(const Duration(minutes: 4)),
      peakElevationDeg: 50,
      riseAzimuthDeg: 247,
      peakAzimuthDeg: 180,
      setAzimuthDeg: 100,
    );

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());
  final now = DateTime.now().toUtc();
  final ready = SkyReady.of(
    events: [
      ev('a', SkyEventType.iss, now.add(const Duration(hours: 3))),
      ev('b', SkyEventType.iss, now.add(const Duration(days: 2))),
      ev('c', SkyEventType.iss, now.add(const Duration(days: 4))),
    ],
    settings: const LookUpSettings(),
    now: now,
    darkness: SkyDarkness.suburbs,
  );

  Future<void> pump(WidgetTester t, {bool still = false, VoidCallback? onNext}) => t.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: buildLookUpTheme(),
          home: MediaQuery(
            data: MediaQueryData(size: const Size(375, 667), disableAnimations: still),
            child: SkyReadyPage(ready: ready, place: 'Austin', onNext: onNext ?? () {}),
          ),
        ),
      ));

  Future<void> run(WidgetTester t, Duration d) async {
    for (var e = Duration.zero; e < d; e += const Duration(milliseconds: 100)) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Pip shows its work, then the summary built from their own sky', (t) async {
    var next = 0;
    await pump(t, onNext: () => next++);
    expect(find.byKey(const Key('sky-ready-working')), findsOneWidget);
    await run(t, const Duration(milliseconds: 300));
    expect(find.text('Finding passes over Austin…'), findsOneWidget);
    await run(t, const Duration(milliseconds: 900));
    expect(find.text('Checking how dark your sky is…'), findsOneWidget);
    expect(find.byKey(const Key('sky-ready')), findsNothing);
    await run(t, skyReadyWork + const Duration(seconds: 1));
    expect(find.byKey(const Key('sky-ready')), findsOneWidget);
    expect(find.text('Your sky over Austin is ready.'), findsOneWidget);
    expect(find.text('3 space station passes over you this week'), findsOneWidget);
    expect(find.text('A suburban glow here: the main constellations show'), findsOneWidget);
    expect(find.byKey(const Key('sky-ready-coming')), findsOneWidget);
    expect(find.textContaining('°'), findsNothing, reason: 'words, never degrees');
    await t.tap(find.byKey(const Key('sky-ready-next')));
    expect(next, 1);
  });

  testWidgets('a tap skips the work', (t) async {
    await pump(t);
    await run(t, const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('sky-ready-working')));
    await run(t, const Duration(seconds: 1));
    expect(find.byKey(const Key('sky-ready')), findsOneWidget);
  });

  testWidgets('Reduce Motion starts at the summary', (t) async {
    await pump(t, still: true);
    await t.pump();
    expect(find.byKey(const Key('sky-ready-working')), findsNothing);
    expect(find.byKey(const Key('sky-ready')), findsOneWidget);
  });
}
