import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/models/sky_event.dart';
import 'package:lookup/domain/plan/tonight_strip.dart';

SkyEvent _ev(String id, DateTime start) => SkyEvent(
      id: id,
      type: SkyEventType.iss,
      start: start,
      peak: start.add(const Duration(minutes: 2)),
      end: start.add(const Duration(minutes: 5)),
      peakElevationDeg: 50,
      riseAzimuthDeg: 300,
      peakAzimuthDeg: 20,
      setAzimuthDeg: 110,
    );

void main() {
  // Nashville, 20 Oct 2026 (sunset about 23:15 UTC, sunrise about 12:00 UTC).
  const lat = 36.17, lon = -86.78;

  test('by day the bar is tonight: dusk ahead, sights inside it, others left off', () {
    final noon = DateTime.utc(2026, 10, 20, 17);
    final tonight = _ev('iss:tonight', DateTime.utc(2026, 10, 21, 0, 30));
    final tomorrow = _ev('iss:tomorrow', DateTime.utc(2026, 10, 22, 0, 30));
    final s = tonightStrip(now: noon, lat: lat, lon: lon, events: [tomorrow, tonight])!;
    expect(s.darkStart.isAfter(noon), isTrue);
    expect(s.darkStart.isBefore(DateTime.utc(2026, 10, 21, 1)), isTrue, reason: 'dark by early evening');
    expect(s.darkEnd.isAfter(DateTime.utc(2026, 10, 21, 10)), isTrue, reason: 'till dawn');
    expect(s.from, s.darkStart.subtract(TonightStrip.margin));
    expect([for (final e in s.sights) e.id], ['iss:tonight']);
    expect(s.covers(noon), isFalse, reason: 'no now dot by day');
  });

  test('after dark the bar is the whole night, with now partway along it', () {
    final late = DateTime.utc(2026, 10, 21, 4); // 11 PM in Nashville
    final s = tonightStrip(now: late, lat: lat, lon: lon, events: const [])!;
    expect(s.darkStart.isBefore(late), isTrue, reason: 'starts at this evening\'s dusk, not now');
    expect(late.difference(s.darkStart), greaterThan(const Duration(hours: 3)));
    expect(s.covers(late), isTrue);
    expect(s.at(late), inExclusiveRange(0.2, 0.6));
  });

  test('no bar where it never gets dark', () {
    final june = DateTime.utc(2026, 6, 21, 12);
    expect(tonightStrip(now: june, lat: 69.65, lon: 18.96, events: const []), isNull);
  });
}
