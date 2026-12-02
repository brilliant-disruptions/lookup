/// Is the phone's compass telling the truth? The camera's height comes from
/// gravity and is always right; its direction comes from the magnetometer,
/// which a car, a railing, a magnet in a case or a compass that hasn't
/// settled can turn by anything up to the whole sky. This compares what the
/// magnetometer measures with the field that should be there (WMM): its
/// strength and how steeply it dips. Neither depends on which way you face,
/// so a compass that's off shows up even though its heading looks normal.
///
/// Pure Dart: the camera screens feed it samples from `services/compass.dart`.
library;

import 'dart:math' as math;

import '../sky/wmm.dart';

/// How the platform rates its own magnetometer, on one scale for both:
/// iOS `CMMagneticFieldCalibrationAccuracy` and Android `SENSOR_STATUS_*`.
enum CompassAccuracy { unknown, unreliable, low, medium, high }

/// One reading: the calibrated field in the device frame (µT; x right, y up
/// the screen, z out of the screen), and how the platform rates it.
class CompassSample {
  const CompassSample(this.x, this.y, this.z, this.accuracy);
  final double x, y, z;
  final CompassAccuracy accuracy;
}

/// What the camera screens act on. [unknown] (no magnetometer reading yet,
/// or none at all) never stops Pip: it's how things were before this check.
enum CompassHealth { unknown, good, confused }

/// The field the magnetometer should see here: strength (µT) and dip
/// (degrees, + down; positive in the north).
({double strengthUt, double dipDeg}) expectedField(double latDeg, double lonDeg, DateTime utc) {
  final f = magneticField(latDeg, lonDeg, decimalYear: decimalYear(utc));
  return (strengthUt: math.sqrt(f.x * f.x + f.y * f.y + f.z * f.z) / 1000, dipDeg: f.inclinationDeg);
}

/// Strength (µT) and dip (degrees, + down) of a reading, with the phone held
/// at [r].
({double strength, double dip}) measuredField(CompassSample s, List<double> r) {
  final strength = math.sqrt(s.x * s.x + s.y * s.y + s.z * s.z);
  if (strength == 0) return (strength: 0, dip: 0);
  final up = r[6] * s.x + r[7] * s.y + r[8] * s.z; // the Earth's field dips down in the north
  return (strength: strength, dip: math.asin((-up / strength).clamp(-1.0, 1.0)) * 180 / math.pi);
}

/// Whether one reading looks like the Earth's field. [r] is the device→world
/// rotation (row-major, z up), used only for which way is down, which
/// gravity sets. Strength within ±[strengthTolerance] and dip within
/// [dipToleranceDeg]: a quiet spot is within a few percent and degrees;
/// metal close by or an uncalibrated bias is well outside.
bool sampleLooksRight(
  CompassSample s,
  List<double> r, {
  required double expectedUt,
  required double expectedDipDeg,
  double strengthTolerance = 0.2,
  double dipToleranceDeg = 10,
}) {
  assert(r.length == 9);
  if (s.accuracy == CompassAccuracy.unreliable) return false;
  final m = measuredField(s, r);
  if (expectedUt <= 0 || (m.strength / expectedUt - 1).abs() > strengthTolerance) return false;
  return (m.dip - expectedDipDeg).abs() <= dipToleranceDeg;
}

/// Readings over time, so one odd sample doesn't stop Pip and one good one
/// doesn't start it again: [confused] once [badFor] of bad readings in a row,
/// back to [good] only after [goodFor] of good ones.
///
/// One reading can't show everything: a magnet in the case adds a field that
/// turns with the phone, and in some poses it lines up to look like the
/// Earth's. But the Earth's field doesn't change as you turn, so readings
/// over the last [spreadWindow] that wander in strength or dip as the phone
/// moves count as bad too.
class CompassCheck {
  CompassCheck({
    required this.expectedUt,
    required this.expectedDipDeg,
    this.badFor = const Duration(milliseconds: 1500),
    this.goodFor = const Duration(seconds: 2),
    this.spreadWindow = const Duration(seconds: 3),
    this.maxStrengthSpread = 0.2,
    this.maxDipSpreadDeg = 12,
  });

  final double expectedUt, expectedDipDeg;
  final Duration badFor, goodFor, spreadWindow;

  /// Biggest wander allowed within [spreadWindow]: strength as a share of
  /// [expectedUt], dip in degrees.
  final double maxStrengthSpread, maxDipSpreadDeg;

  final _recent = <({DateTime at, double strength, double dip})>[];

  CompassHealth _health = CompassHealth.unknown;
  CompassHealth get health => _health;

  /// When the current run of bad (or good) readings started.
  DateTime? _badSince, _goodSince;

  /// When the compass last became confused; null while it never has.
  DateTime? confusedSince;

  /// Adds a reading taken at [at] with the phone held at [r]; returns the
  /// health after it.
  CompassHealth add(CompassSample s, List<double> r, DateTime at) {
    _recent.removeWhere((e) => at.difference(e.at) > spreadWindow);
    var ok = sampleLooksRight(s, r, expectedUt: expectedUt, expectedDipDeg: expectedDipDeg);
    if (ok) {
      // Only readings that pass on their own are compared, so one glitch
      // doesn't count against the next few seconds.
      final m = measuredField(s, r);
      _recent.add((at: at, strength: m.strength, dip: m.dip));
      ok = _steady;
    }
    if (ok) {
      _badSince = null;
      _goodSince ??= at;
      if (_health != CompassHealth.good && at.difference(_goodSince!) >= _goodWindow) _health = CompassHealth.good;
    } else {
      _goodSince = null;
      _badSince ??= at;
      if (_health != CompassHealth.confused && at.difference(_badSince!) >= badFor) {
        _health = CompassHealth.confused;
        confusedSince = at;
      }
    }
    return _health;
  }

  bool get _steady {
    var sLo = double.infinity, sHi = -double.infinity, dLo = double.infinity, dHi = -double.infinity;
    for (final e in _recent) {
      sLo = math.min(sLo, e.strength);
      sHi = math.max(sHi, e.strength);
      dLo = math.min(dLo, e.dip);
      dHi = math.max(dHi, e.dip);
    }
    return sHi - sLo <= maxStrengthSpread * expectedUt && dHi - dLo <= maxDipSpreadDeg;
  }

  /// Coming back from confused takes the full [goodFor]; the first verdict
  /// only needs a short run, so Pip isn't held up when all is well.
  Duration get _goodWindow => _health == CompassHealth.confused ? goodFor : const Duration(milliseconds: 300);
}
