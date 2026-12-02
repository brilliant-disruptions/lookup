import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/finder/bright_spot.dart';
import 'package:lookup/domain/finder/heading_fix.dart';
import 'package:lookup/domain/finder/pointing.dart';

import 'compass_check_test.dart' show pose;

void main() {
  test('turning the heading moves every azimuth and no height', () {
    for (final (yaw, pitch) in [(0.0, 20.0), (123.0, 45.0), (300.0, 70.0)]) {
      final r = pose(yaw, pitch);
      final before = cameraDirection(r);
      final after = cameraDirection(rotateHeading(r, 140));
      expect(azimuthDelta(before.azimuthDeg, after.azimuthDeg), closeTo(140, 1e-6));
      expect(after.elevationDeg, closeTo(before.elevationDeg, 1e-9));
    }
  });

  const moon = AlignBody(id: 'moon', azimuthDeg: 200, altitudeDeg: 30, mag: -12, isMoon: true);
  const venus = AlignBody(id: 'planet:venus', azimuthDeg: 250, altitudeDeg: 31, mag: -4.3);
  const jupiter = AlignBody(id: 'planet:jupiter', azimuthDeg: 100, altitudeDeg: 30, mag: -2.6);
  const saturn = AlignBody(id: 'planet:saturn', azimuthDeg: 140, altitudeDeg: 30, mag: 0.7);
  const moonSpot = BrightSpot(offAxisDeg: 1, sizeDeg: 1, pixels: 500);
  const planetSpot = BrightSpot(offAxisDeg: 1, sizeDeg: 0.2, pixels: 20);
  final t0 = DateTime.utc(2026, 10, 20, 21);

  /// Frames every 200 ms; [aim] gives where the (wrong) compass says the
  /// camera points at frame i. Returns the first fix offered, if any.
  double? run(SkyAlign a, SkyDir Function(int i) aim, BrightSpot? spot, List<AlignBody> bodies,
      {int frames = 15, double maxFixDeg = 180}) {
    for (var i = 0; i < frames; i++) {
      final fix = a.add(
          camera: aim(i),
          spot: spot,
          bodies: bodies,
          at: t0.add(Duration(milliseconds: 200 * i)),
          fixDeg: 0,
          maxFixDeg: maxFixDeg);
      if (fix != null) return fix;
    }
    return null;
  }

  test('pointed at the Moon with the compass on the other side of the sky: fixed', () {
    final fix = run(SkyAlign(), (i) => SkyDir(20 + (i % 3) * 0.5, 30.5), moonSpot, [moon, jupiter]);
    expect(fix, isNotNull);
    expect(azimuthDelta(fix!, 180), closeTo(0, 2));
  });

  test('a big fix waits longer than a small one', () {
    final a = SkyAlign();
    var frames = 0;
    for (var i = 0; i < 20; i++) {
      frames++;
      if (a.add(camera: const SkyDir(20, 30), spot: moonSpot, bodies: [moon], at: t0.add(Duration(milliseconds: 200 * i)), fixDeg: 0) != null) break;
    }
    expect(frames, greaterThanOrEqualTo(11)); // 10 looks over 2 s
    final b = SkyAlign();
    frames = 0;
    for (var i = 0; i < 20; i++) {
      frames++;
      if (b.add(camera: const SkyDir(225, 30), spot: venus.isMoon ? moonSpot : planetSpot, bodies: [venus], at: t0.add(Duration(milliseconds: 200 * i)), fixDeg: 0) != null) break;
    }
    expect(frames, 7); // 6 looks over 1.2 s
  });

  test('already about right: left alone', () {
    expect(run(SkyAlign(), (i) => const SkyDir(203, 30), moonSpot, [moon]), isNull);
  });

  test('a fix adds to the one in use', () {
    final a = SkyAlign();
    double? fix;
    for (var i = 0; i < 15 && fix == null; i++) {
      fix = a.add(camera: const SkyDir(180, 30), spot: moonSpot, bodies: [moon], at: t0.add(Duration(milliseconds: 200 * i)), fixDeg: 170);
    }
    expect(fix, closeTo(-170, 0.01)); // 190°, kept within ±180°
  });

  test('two bright planets at that height: no guess', () {
    const twin = AlignBody(id: 'planet:jupiter', azimuthDeg: 100, altitudeDeg: 31, mag: -2.6);
    expect(run(SkyAlign(), (i) => const SkyDir(20, 31), planetSpot, [venus, twin]), isNull);
  });

  test('a light at a height where nothing bright is (a streetlight, a window): ignored', () {
    expect(run(SkyAlign(), (i) => const SkyDir(20, 12), planetSpot, [moon, venus, jupiter]), isNull);
  });

  test('faint planets and things too low or too high aren\'t used', () {
    expect(run(SkyAlign(), (i) => const SkyDir(20, 30), planetSpot, [saturn]), isNull);
    const low = AlignBody(id: 'planet:venus', azimuthDeg: 250, altitudeDeg: 3, mag: -4.3);
    expect(run(SkyAlign(), (i) => const SkyDir(20, 3), planetSpot, [low]), isNull);
    const high = AlignBody(id: 'moon', azimuthDeg: 250, altitudeDeg: 80, mag: -12, isMoon: true);
    expect(run(SkyAlign(), (i) => const SkyDir(20, 80), moonSpot, [high]), isNull);
  });

  test('a light too big for a planet isn\'t taken for one', () {
    expect(run(SkyAlign(), (i) => const SkyDir(20, 30), moonSpot, [jupiter]), isNull);
  });

  test('a light that stays put while the phone turns (a plane, a hot pixel) never agrees with itself', () {
    expect(run(SkyAlign(), (i) => SkyDir(20 + i * 4.0, 30), moonSpot, [moon], frames: 30), isNull);
  });

  test('with a compass that checks out, only a small fix is allowed', () {
    expect(run(SkyAlign(), (i) => const SkyDir(20, 30), moonSpot, [moon], maxFixDeg: 40), isNull);
    expect(run(SkyAlign(), (i) => const SkyDir(180, 30), moonSpot, [moon], maxFixDeg: 40), closeTo(20, 0.01));
  });

  test('a long gap starts the count again', () {
    final a = SkyAlign();
    for (var i = 0; i < 5; i++) {
      expect(a.add(camera: const SkyDir(180, 30), spot: moonSpot, bodies: [moon], at: t0.add(Duration(milliseconds: 200 * i)), fixDeg: 0), isNull);
    }
    final later = t0.add(const Duration(seconds: 5));
    expect(a.add(camera: const SkyDir(180, 30), spot: moonSpot, bodies: [moon], at: later, fixDeg: 0), isNull);
    expect(a.add(camera: const SkyDir(180, 30), spot: moonSpot, bodies: [moon], at: later.add(const Duration(milliseconds: 200)), fixDeg: 0), isNull);
  });

  group('HeadingFixBook', () {
    test('a fix lasts ten minutes', () {
      final b = HeadingFixBook()..set(190, t0);
      expect(b.offsetDeg(t0.add(const Duration(minutes: 9))), closeTo(-170, 1e-9));
      expect(b.offsetDeg(t0.add(const Duration(minutes: 11))), 0);
    });

    test('the compass coming good again drops the fix', () {
      final b = HeadingFixBook()..set(40, t0);
      b.compassChanged(CompassHealthChange.confused);
      expect(b.offsetDeg(t0), 40);
      b.compassChanged(CompassHealthChange.recovered);
      expect(b.offsetDeg(t0), 0);
    });

    test('a confused compass stops Pip unless the sky fixed it since', () {
      final b = HeadingFixBook();
      final confused = t0.add(const Duration(seconds: 10));
      final now = t0.add(const Duration(seconds: 30));
      expect(b.canGuide(compassConfused: false, confusedSince: null, now: now), isTrue);
      expect(b.canGuide(compassConfused: true, confusedSince: confused, now: now), isFalse);
      b.set(30, t0); // before the confusion: no good
      expect(b.canGuide(compassConfused: true, confusedSince: confused, now: now), isFalse);
      b.set(30, t0.add(const Duration(seconds: 20)));
      expect(b.canGuide(compassConfused: true, confusedSince: confused, now: now), isTrue);
      // Still confused: a fix made facing one way is soon worth checking again.
      final later = t0.add(const Duration(minutes: 2, seconds: 21));
      expect(b.canGuide(compassConfused: true, confusedSince: confused, now: later), isFalse);
      expect(b.offsetDeg(later), 30, reason: 'still turns the sky; Pip just stops leading on it');
    });
  });
}
