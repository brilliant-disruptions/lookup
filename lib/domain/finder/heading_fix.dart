/// Putting the compass right from the sky itself. When the camera holds the
/// Moon or a bright planet near the middle of the frame, we know exactly
/// where it is; if the compass says the camera faces somewhere else, the
/// compass is off by the difference. Only the heading can be off (height
/// comes from gravity), so the whole fix is one turn about the vertical.
///
/// It's careful on purpose: a fix needs one body that fits (the right height
/// in the sky, the right size, nothing else bright there that could be it),
/// held steady for a moment, and agreeing with itself. A streetlight, a
/// plane or a hot pixel doesn't sit still at the right height in the sky
/// while the phone moves. A wrong fix would be worse than none.
///
/// Pure Dart.
library;

import 'dart:math' as math;

import 'bright_spot.dart';
import 'pointing.dart';

/// [r] (device→world, row-major, as in [cameraDirection]) turned about the
/// vertical so every azimuth read from it is [offsetDeg] more (clockwise).
/// Heights don't change.
List<double> rotateHeading(List<double> r, double offsetDeg) {
  assert(r.length == 9);
  if (offsetDeg == 0) return r;
  final d = offsetDeg * math.pi / 180;
  final c = math.cos(d), s = math.sin(d);
  return [
    for (var j = 0; j < 3; j++) r[j] * c + r[3 + j] * s,
    for (var j = 0; j < 3; j++) -r[j] * s + r[3 + j] * c,
    r[6],
    r[7],
    r[8],
  ];
}

/// Something in the sky bright enough to line the compass up on, and where
/// it is now (true azimuth).
class AlignBody {
  const AlignBody({required this.id, required this.azimuthDeg, required this.altitudeDeg, required this.mag, this.isMoon = false});
  final String id;
  final double azimuthDeg, altitudeDeg, mag;
  final bool isMoon;
}

/// Only the Moon and planets at least this bright: nothing else in the night
/// sky saturates a phone camera on its own.
const alignMaxMag = -2.0;

/// The one body [spot] can be, seen by a camera pointing at [camera], or
/// null when none fits or more than one might.
AlignBody? matchSpot(SkyDir camera, BrightSpot spot, Iterable<AlignBody> bodies) {
  AlignBody? found;
  for (final b in bodies) {
    // Low down there are lit things on the ground; high up, azimuth means
    // little and a small height error swings it a lot.
    if (b.altitudeDeg < 5 || b.altitudeDeg > 70) continue;
    if (!b.isMoon && b.mag > alignMaxMag) continue;
    final sizeOk = b.isMoon ? spot.sizeDeg >= 0.15 && spot.sizeDeg <= 3 : spot.sizeDeg <= 0.8;
    if (!sizeOk) continue;
    // Gravity gives the camera's height truly: the light is within its
    // off-axis distance of the middle, so the body must be too, in height.
    if ((camera.elevationDeg - b.altitudeDeg).abs() > spot.offAxisDeg + 2) continue;
    if (found != null) return null;
    found = b;
  }
  return found;
}

class _Look {
  const _Look(this.at, this.residualDeg, this.uncertaintyDeg);
  final DateTime at;
  final double residualDeg, uncertaintyDeg;
}

/// Watches frames for a body near the middle and works out how far the
/// compass is off. Feed it every analysed frame with [add]; it returns a
/// new heading fix (degrees to add to every azimuth) when it's sure.
class SkyAlign {
  SkyAlign({
    this.minLooks = 6,
    this.minSpan = const Duration(milliseconds: 1200),
    this.bigLooks = 10,
    this.bigSpan = const Duration(seconds: 2),
    this.bigDeg = 45,
    this.maxSpreadDeg = 6,
    this.marginDeg = 4,
  });

  final int minLooks, bigLooks;
  final Duration minSpan, bigSpan;
  final double bigDeg, maxSpreadDeg, marginDeg;

  final _looks = <_Look>[];
  String? _body;

  /// [camera] is where the camera points with the fix already in use
  /// ([fixDeg]); [spot] is what the frame showed (null: nothing). The answer
  /// is the new total fix, or null to keep [fixDeg]. [maxFixDeg] caps how
  /// big a fix may be: small when the compass's own check says it's fine.
  double? add({
    required SkyDir camera,
    required BrightSpot? spot,
    required Iterable<AlignBody> bodies,
    required DateTime at,
    required double fixDeg,
    double maxFixDeg = 180,
  }) {
    final body = spot == null ? null : matchSpot(camera, spot, bodies);
    if (body == null || spot == null) {
      // Nothing usable in this frame. A short gap is fine (a blink of the
      // auto-exposure); a long one starts over.
      if (_looks.isNotEmpty && at.difference(_looks.last.at) > const Duration(seconds: 1)) _reset();
      return null;
    }
    if (body.id != _body || (_looks.isNotEmpty && at.difference(_looks.last.at) > const Duration(seconds: 1))) _reset();
    _body = body.id;
    final cosAlt = math.cos(body.altitudeDeg * math.pi / 180);
    _looks.add(_Look(
      at,
      azimuthDelta(camera.azimuthDeg, body.azimuthDeg),
      (spot.offAxisDeg + 1) / cosAlt,
    ));
    // Keep the last few seconds only.
    _looks.removeWhere((l) => at.difference(l.at) > const Duration(seconds: 4));

    final span = at.difference(_looks.first.at);
    if (_looks.length < minLooks || span < minSpan) return null;
    final residuals = [for (final l in _looks) l.residualDeg];
    final mid = _circularMedian(residuals);
    final spread = residuals.map((d) => azimuthDelta(mid, d).abs()).reduce(math.max);
    if (spread > maxSpreadDeg) return null;
    if (mid.abs() > bigDeg && (_looks.length < bigLooks || span < bigSpan)) return null;
    final unc = ([for (final l in _looks) l.uncertaintyDeg]..sort())[_looks.length ~/ 2];
    if (mid.abs() <= unc + marginDeg) return null; // already about right
    final next = azimuthDelta(0, fixDeg + mid);
    if (next.abs() > maxFixDeg) return null;
    _reset();
    return next;
  }

  void _reset() {
    _looks.clear();
    _body = null;
  }
}

/// The middle value of angles that are close together, taken around the
/// first one so the ±180° seam doesn't split them.
double _circularMedian(List<double> deg) {
  final ref = deg.first;
  final rel = [for (final d in deg) azimuthDelta(ref, d)]..sort();
  return azimuthDelta(0, ref + rel[rel.length ~/ 2]);
}

/// The fix in use, shared by every camera screen, and whether Pip may lead.
///
/// A fix lasts [lifetime] (the compass drifts, and people move about). It's
/// dropped when the compass comes good again after being confused: the
/// phone has just recalibrated, so the old difference no longer holds.
/// While the compass is confused, Pip only leads on a fix made since the
/// confusion began, and only for [confusedTrust] after it: whatever
/// confuses a compass (a magnet in the case, a car) turns it by different
/// amounts as you face different ways, so a fix made facing the Moon holds
/// near there and is soon worth checking again. Otherwise Pip would lead
/// with numbers it knows are wrong.
class HeadingFixBook {
  HeadingFixBook({this.lifetime = const Duration(minutes: 10), this.confusedTrust = const Duration(minutes: 2)});

  final Duration lifetime, confusedTrust;
  double _offset = 0;
  DateTime? _at;

  /// When the fix in use was made; null when there's none.
  DateTime? fixedAt(DateTime now) => _at != null && now.difference(_at!) <= lifetime ? _at : null;

  /// Degrees to add to every azimuth the compass gives.
  double offsetDeg(DateTime now) => fixedAt(now) == null ? 0 : _offset;

  void set(double offsetDeg, DateTime at) {
    _offset = azimuthDelta(0, offsetDeg);
    _at = at;
  }

  void clear() {
    _offset = 0;
    _at = null;
  }

  /// Called when the compass check changes its mind.
  void compassChanged(CompassHealthChange change) {
    if (change == CompassHealthChange.recovered) clear();
  }

  /// Whether directions can be trusted enough for Pip to lead and for a
  /// centred thing to be named (and caught).
  bool canGuide({required bool compassConfused, required DateTime? confusedSince, required DateTime now}) {
    if (!compassConfused) return true;
    final at = fixedAt(now);
    return at != null &&
        confusedSince != null &&
        !at.isBefore(confusedSince) &&
        now.difference(at) <= confusedTrust;
  }
}

enum CompassHealthChange { none, confused, recovered }
