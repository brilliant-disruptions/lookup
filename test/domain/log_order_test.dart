import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/log/checklist.dart';
import 'package:lookup/domain/log/log_order.dart';
import 'package:lookup/domain/log/sighting.dart';
import 'package:lookup/domain/log/sky_log.dart';
import 'package:lookup/domain/models/sky_event.dart';

final _now = DateTime.utc(2026, 11, 1, 18);

Sighting _s(String id, {SkyEventType? type, int day = 20}) =>
    Sighting(eventId: id, seen: true, at: DateTime.utc(2026, 10, day), type: type);

SkyEvent _ev(String id, SkyEventType type, Duration inFuture) => SkyEvent(
      id: id,
      type: type,
      start: _now.add(inFuture),
      peak: _now.add(inFuture),
      end: _now.add(inFuture + const Duration(minutes: 5)),
      peakElevationDeg: 40,
      riseAzimuthDeg: 200,
      peakAzimuthDeg: 180,
      setAzimuthDeg: 100,
    );

void main() {
  test('caught kinds come first, latest catch first', () {
    final items = skyChecklist([
      _s('obj:planet:saturn', type: SkyEventType.skyObject, day: 22),
      _s('iss:a', day: 25),
      _s('obj:moon:20261019', type: SkyEventType.skyObject, day: 19),
    ]);
    final g = checklistGroups(items, const {});
    expect(g.caught.map((i) => i.key), ['iss', 'planet:saturn', 'moon']);
    expect(g.toCatch.any((i) => i.seen), isFalse);
    expect(g.caught.length + g.toCatch.length, items.length);
  });

  test('still to catch: a real chance soonest first, then the list\'s own easy-first order', () {
    final items = skyChecklist(const []);
    final g = checklistGroups(items, {
      'meteorShower': _now.add(const Duration(days: 12)),
      'planet:saturn': _now,
    });
    expect(g.toCatch.take(3).map((i) => i.key), ['planet:saturn', 'meteorShower', 'moon']);
    expect(g.toCatch.last.key, 'solarEclipse');
  });

  test('a kind\'s next chance is its soonest coming event, never one that\'s over', () {
    final items = skyChecklist(const []);
    ChecklistItem item(String key) => items.singleWhere((i) => i.key == key);
    final events = [
      _ev('meteor-GEM:2026', SkyEventType.meteorShower, const Duration(days: 12)),
      _ev('meteor-LEO:2026', SkyEventType.meteorShower, const Duration(days: 4)),
      _ev('meteor-old', SkyEventType.meteorShower, const Duration(days: -3)),
      _ev('aurora:x', SkyEventType.auroraOutlook, const Duration(hours: 5)),
    ];
    expect(kindChance(item('meteorShower'), events, _now)!.id, 'meteor-LEO:2026');
    expect(kindChance(item('aurora'), events, _now)!.id, 'aurora:x', reason: 'an outlook counts for the aurora');
    expect(kindChance(item('planet:saturn'), events, _now), isNull, reason: 'planets come from the map, not events');
    expect(kindChance(item('lunarEclipse'), events, _now), isNull);
  });

  test('badges: earned first (latest first), then up next by real chance, secrets last', () {
    final log = SkyLog.from([
      for (var i = 0; i < 3; i++) Sighting(eventId: 'iss:$i', seen: true, at: _now.subtract(Duration(days: 10 - i)), type: SkyEventType.iss),
    ], onboardedAt: _now.subtract(const Duration(days: 20)));
    final events = [
      _ev('starlink:t', SkyEventType.starlinkTrain, const Duration(days: 2)),
      _ev('launch:1', SkyEventType.rocketLaunch, const Duration(days: 5)),
    ];
    final g = badgeGroups(log.badges, events, _now);
    expect(g.sewnOn.map((b) => b.id), containsAll(['looked-up', 'first-light', 'station-spotter']));
    expect(g.sewnOn.every((b) => b.earned), isTrue);
    for (var i = 1; i < g.sewnOn.length; i++) {
      expect(g.sewnOn[i - 1].lastStepAt!.isBefore(g.sewnOn[i].lastStepAt!), isFalse, reason: 'latest first');
    }
    // Any catch counts towards Regular, so the train in two days is its chance too.
    expect(g.upNext.map((b) => b.id), ['regular', 'train-spotter', 'liftoff'], reason: 'soonest real chance first');
    expect(g.upNext.length, lessThanOrEqualTo(3));
    expect(g.rest.any((b) => b.earned), isFalse);
    expect(g.rest.last.hidden, isTrue, reason: 'secrets last');
    final all = [...g.sewnOn, ...g.upNext, ...g.rest];
    expect(all.length, log.badges.length, reason: 'every patch, once');
    expect(all.map((b) => b.id).toSet().length, all.length);
  });

  test('this season\'s patches are left out, to be shown on their own', () {
    final log = SkyLog.from(const [], onboardedAt: _now.subtract(const Duration(days: 2)));
    final g = badgeGroups(log.badges, const [], _now, skip: {'liftoff'});
    expect([...g.sewnOn, ...g.upNext, ...g.rest].any((b) => b.id == 'liftoff'), isFalse);
  });
}
