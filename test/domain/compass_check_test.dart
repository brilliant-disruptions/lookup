import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/finder/compass_check.dart';
import 'package:lookup/domain/sky/wmm.dart';

/// Device→world rotation (row-major): turned [yawDeg] clockwise from north,
/// then tilted [pitchDeg] up about the device's x axis.
List<double> pose(double yawDeg, double pitchDeg) {
  final y = -yawDeg * math.pi / 180, p = pitchDeg * math.pi / 180;
  final rz = [math.cos(y), -math.sin(y), 0.0, math.sin(y), math.cos(y), 0.0, 0.0, 0.0, 1.0];
  final rx = [1.0, 0.0, 0.0, 0.0, math.cos(p), -math.sin(p), 0.0, math.sin(p), math.cos(p)];
  return [
    for (var i = 0; i < 3; i++)
      for (var j = 0; j < 3; j++) rz[i * 3] * rx[j] + rz[i * 3 + 1] * rx[3 + j] + rz[i * 3 + 2] * rx[6 + j],
  ];
}

/// What a magnetometer held at [r] reads in the Earth's field (µT), plus a
/// [bias] in the device frame (a magnet in the case, an uncalibrated chip).
CompassSample reading(List<double> r, MagneticField f,
    {List<double> bias = const [0, 0, 0], CompassAccuracy acc = CompassAccuracy.high}) {
  final w = [f.y / 1000, f.x / 1000, -f.z / 1000]; // ENU
  double d(int j) => r[j] * w[0] + r[3 + j] * w[1] + r[6 + j] * w[2] + bias[j];
  return CompassSample(d(0), d(1), d(2), acc);
}

void main() {
  final utc = DateTime.utc(2026, 10, 20, 21);
  const lat = 51.5, lon = -0.1; // London
  final field = magneticField(lat, lon, decimalYear: decimalYear(utc));
  final want = expectedField(lat, lon, utc);

  test('the expected field here is the Earth\'s (about 49 µT, dipping 66°)', () {
    expect(want.strengthUt, closeTo(49, 2));
    expect(want.dipDeg, closeTo(66, 2));
  });

  test('a true reading looks right whichever way the phone faces or tilts', () {
    for (final yaw in <double>[0, 90, 200, 315]) {
      for (final pitch in <double>[0, 45, 90]) {
        final r = pose(yaw, pitch);
        expect(sampleLooksRight(reading(r, field), r, expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg), isTrue,
            reason: 'yaw $yaw pitch $pitch');
      }
    }
  });

  test('a magnet nearby (too strong) or a bias that bends the dip is caught', () {
    final r = pose(30, 60);
    bool ok(CompassSample s) => sampleLooksRight(s, r, expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg);
    expect(ok(reading(r, field, bias: [60, 0, 0])), isFalse); // far too strong
    expect(ok(reading(r, field, bias: [0, 0, -40])), isFalse);
    expect(ok(reading(r, field, bias: [0, 30, 0])), isFalse); // dip bent
  });

  test('a magnet that hides in one pose shows itself as the phone turns', () {
    // At this pose a magnet in the case gives a reading the Earth could:
    // the right dip and near enough the strength, yet the heading is far off.
    final r = pose(30, 60);
    const bias = [25.0, 0.0, 12.0];
    expect(sampleLooksRight(reading(r, field, bias: bias), r, expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg),
        isTrue);
    // Looking about the sky with it, the reading wanders; the Earth's doesn't.
    final c = CompassCheck(expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg);
    final t0 = DateTime.utc(2026, 10, 20, 21);
    for (var i = 0; i <= 40; i++) {
      final p = pose(30.0 + i * 6, 60);
      c.add(reading(p, field, bias: bias), p, t0.add(Duration(milliseconds: 100 * i)));
    }
    expect(c.health, CompassHealth.confused);
    final clean = CompassCheck(expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg);
    for (var i = 0; i <= 40; i++) {
      final p = pose(30.0 + i * 6, 20.0 + i);
      clean.add(reading(p, field), p, t0.add(Duration(milliseconds: 100 * i)));
    }
    expect(clean.health, CompassHealth.good);
  });

  test('the platform saying unreliable is trusted', () {
    final r = pose(0, 50);
    expect(
        sampleLooksRight(reading(r, field, acc: CompassAccuracy.unreliable), r,
            expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg),
        isFalse);
  });

  group('CompassCheck', () {
    final r = pose(120, 40);
    final good = reading(r, field);
    final bad = reading(r, field, bias: [60, 0, 0]);
    final t0 = DateTime.utc(2026, 10, 20, 21);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

    test('unknown until it has heard, then good quickly', () {
      final c = CompassCheck(expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg);
      expect(c.health, CompassHealth.unknown);
      c.add(good, r, at(0));
      expect(c.health, CompassHealth.unknown);
      c.add(good, r, at(400));
      expect(c.health, CompassHealth.good);
    });

    test('one odd reading doesn\'t confuse it; a run of them does', () {
      final c = CompassCheck(expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg);
      c.add(good, r, at(0));
      c.add(good, r, at(400));
      c.add(bad, r, at(500));
      c.add(good, r, at(600));
      expect(c.health, CompassHealth.good);
      for (var ms = 700; ms <= 2300; ms += 100) {
        c.add(bad, r, at(ms));
      }
      expect(c.health, CompassHealth.confused);
      expect(c.confusedSince, at(2200));
    });

    test('back to good only after two good seconds', () {
      final c = CompassCheck(expectedUt: want.strengthUt, expectedDipDeg: want.dipDeg);
      for (var ms = 0; ms <= 1600; ms += 100) {
        c.add(bad, r, at(ms));
      }
      expect(c.health, CompassHealth.confused);
      c.add(good, r, at(1700));
      c.add(good, r, at(3000));
      expect(c.health, CompassHealth.confused);
      c.add(good, r, at(3700));
      expect(c.health, CompassHealth.good);
    });
  });
}
