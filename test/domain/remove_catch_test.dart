import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/log/remove_catch.dart';
import 'package:lookup/domain/log/sighting.dart';
import 'package:lookup/domain/models/sky_event.dart';

Sighting _iss(int i, {double el = 40}) {
  final at = DateTime.utc(2026, 11, 1 + i, 23);
  return Sighting(eventId: 'iss:$i', seen: true, at: at, eventTime: at, type: SkyEventType.iss, peakElevationDeg: el);
}

void main() {
  test('removing the fifth pass takes Station spotter back to bronze', () {
    final all = [for (var i = 0; i < 5; i++) _iss(i)];
    expect(removalCosts(all, 'iss:4'), ['Station spotter goes back to bronze']);
  });

  test('removing the only overhead pass takes Straight up off; a sixth pass costs nothing', () {
    final all = [for (var i = 0; i < 5; i++) _iss(i), _iss(5, el: 85)];
    expect(removalCosts(all, 'iss:5'), contains('Straight up comes off'));
    final more = [for (var i = 0; i < 6; i++) _iss(i)];
    expect(removalCosts(more, 'iss:5'), isEmpty);
  });

  test('removing the only catch takes its first patches off, but not Looked up from setting up', () {
    final costs = removalCosts([_iss(0)], 'iss:0', onboardedAt: DateTime.utc(2026, 10, 30));
    expect(costs, containsAll(['First light comes off', 'Station spotter comes off']));
    expect(costs.where((c) => c.startsWith('Looked up')), isEmpty);
  });

  test('a "missed it" answer was never a catch, so taking it out costs nothing', () {
    final missed = Sighting(eventId: 'iss:9', seen: false, at: DateTime.utc(2026, 11, 9, 23), type: SkyEventType.iss);
    expect(removalCosts([_iss(0), missed], 'iss:9'), isEmpty);
  });
}
