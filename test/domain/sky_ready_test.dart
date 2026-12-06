import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/models/settings.dart';
import 'package:lookup/domain/models/sky_event.dart';
import 'package:lookup/domain/onboarding/sky_ready.dart';
import 'package:lookup/domain/sky/visibility.dart';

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
  final now = DateTime.utc(2026, 10, 21, 20);
  final events = [
    ev('gone', SkyEventType.iss, now.subtract(const Duration(hours: 1))),
    ev('train', SkyEventType.starlinkTrain, now.add(const Duration(hours: 1))),
    ev('a', SkyEventType.iss, now.add(const Duration(hours: 2))),
    ev('b', SkyEventType.iss, now.add(const Duration(days: 3))),
    ev('later', SkyEventType.iss, now.add(const Duration(days: 8))),
    ev('transit', SkyEventType.issTransit, now.add(const Duration(minutes: 30))),
  ];

  test('counts only the passes still to come this week', () {
    final r = SkyReady.of(events: events, settings: const LookUpSettings(), now: now);
    expect(r.wantsStation, isTrue);
    expect(r.passesThisWeek, 2);
  });

  test('next is what their plan would tell them about: no LookUp+ on free, no transits', () {
    final free = SkyReady.of(events: events, settings: const LookUpSettings(), now: now);
    expect(free.next?.id, 'a', reason: 'the train is LookUp+, the transit is never pushed');
    final plus = SkyReady.of(events: events, settings: const LookUpSettings(isPlus: true), now: now);
    expect(plus.next?.id, 'train');
  });

  test('a kind switched off is neither counted nor next', () {
    const s = LookUpSettings(issEnabled: false, auroraEnabled: false);
    final r = SkyReady.of(events: events, settings: s, now: now);
    expect((r.wantsStation, r.passesThisWeek, r.next), (false, 0, null));
    expect(r.kinds, _onByDefault() - 2, reason: 'both are on by default');
  });

  test('kinds follow the pick page\'s six switches', () {
    expect(SkyReady.of(events: const [], settings: const LookUpSettings(), now: now).kinds, _onByDefault());
    const none = LookUpSettings(
      issEnabled: false,
      meteorsEnabled: false,
      eclipsesEnabled: false,
      pairingsEnabled: false,
      starlinkEnabled: false,
      auroraEnabled: false,
    );
    expect(SkyReady.of(events: const [], settings: none, now: now).kinds, 0);
  });

  test('lines: darkness only when known, next only when there is one', () {
    final bare = SkyReady.of(events: const [], settings: const LookUpSettings(), now: now);
    expect(bare.lines, 2);
    final full = SkyReady.of(events: events, settings: const LookUpSettings(), now: now, darkness: SkyDarkness.suburbs);
    expect(full.lines, 4);
  });
}

int _onByDefault() {
  const s = LookUpSettings();
  return [s.issEnabled, s.meteorsEnabled, s.eclipsesEnabled && s.moonriseEnabled, s.pairingsEnabled, s.starlinkEnabled, s.auroraEnabled]
      .where((x) => x)
      .length;
}
