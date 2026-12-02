/// The magnetometer, for checking the compass the camera screens steer by
/// (`domain/finder/compass_check.dart`), and the heading fix they share
/// (`domain/finder/heading_fix.dart`). Readings come through the native
/// channel in MainActivity.kt (TYPE_MAGNETIC_FIELD) and
/// ios/Runner/AppDelegate.swift (Core Motion's calibrated field).
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import '../domain/finder/compass_check.dart';
import '../domain/finder/heading_fix.dart';

const _channel = EventChannel('lookup/compass');

bool get _mobile {
  try {
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
}

/// Field readings in the device frame, about ten a second while listened
/// to. Nothing at all on a phone without a magnetometer: the check then
/// stays [CompassHealth.unknown] and never stops Pip.
Stream<CompassSample> compassSamples() {
  if (!_mobile) return const Stream.empty();
  return _channel
      .receiveBroadcastStream()
      .map((e) {
        final v = (e as List).cast<num>();
        final accuracy = switch (v.length > 3 ? v[3].round() : -1) {
          0 => CompassAccuracy.unreliable,
          1 => CompassAccuracy.low,
          2 => CompassAccuracy.medium,
          3 => CompassAccuracy.high,
          _ => CompassAccuracy.unknown,
        };
        return CompassSample(v[0].toDouble(), v[1].toDouble(), v[2].toDouble(), accuracy);
      })
      .handleError((Object _) {});
}

/// The heading fix every camera screen uses: [deviceRotation] turns its
/// rotations by it, so a fix made in the sky camera also puts the Finder,
/// Catch it and the Pro camera right.
final headingFixes = HeadingFixBook();

/// Watches the compass while a camera screen is open: feed it each rotation
/// with [rotation]; it reads the magnetometer itself, keeps [health], and
/// tells [headingFixes] when the compass comes good again (the phone has
/// recalibrated, so an old fix no longer holds).
class CompassWatch {
  CompassWatch({
    required double latDeg,
    required double lonDeg,
    Stream<CompassSample>? samples,
    DateTime Function()? clock,
    this.onChange,
  }) : _clock = clock ?? DateTime.now {
    final f = expectedField(latDeg, lonDeg, _clock().toUtc());
    _check = CompassCheck(expectedUt: f.strengthUt, expectedDipDeg: f.dipDeg);
    _sub = (samples ?? compassSamples()).listen(_add);
  }

  final DateTime Function() _clock;
  late final CompassCheck _check;
  StreamSubscription<CompassSample>? _sub;
  List<double>? _r;

  /// Called whenever [health] changes.
  final void Function(CompassHealth health)? onChange;

  CompassHealth get health => _check.health;
  bool get confused => health == CompassHealth.confused;
  DateTime? get confusedSince => _check.confusedSince;

  /// The phone's latest rotation (only which way is down is used).
  void rotation(List<double> r) => _r = r;

  void _add(CompassSample s) {
    final r = _r;
    if (r == null) return;
    final before = _check.health;
    final after = _check.add(s, r, _clock());
    if (after == before) return;
    headingFixes.compassChanged(switch ((before, after)) {
      (_, CompassHealth.confused) => CompassHealthChange.confused,
      (CompassHealth.confused, CompassHealth.good) => CompassHealthChange.recovered,
      _ => CompassHealthChange.none,
    });
    onChange?.call(after);
  }

  /// Whether Pip may lead and name what's in the middle right now.
  bool canGuide([DateTime? now]) =>
      headingFixes.canGuide(compassConfused: confused, confusedSince: confusedSince, now: now ?? _clock());

  void dispose() {
    unawaited(_sub?.cancel());
    _sub = null;
  }
}
