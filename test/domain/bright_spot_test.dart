import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/finder/bright_spot.dart';

const w = 1080, h = 1920;

/// A dark frame (one byte a pixel) with round lights of [radius] px at
/// [spots] (pixels from the middle).
Uint8List frame({int sky = 18, List<(double, double, double)> spots = const []}) {
  final b = Uint8List(w * h)..fillRange(0, w * h, sky);
  for (final (dx, dy, radius) in spots) {
    final cx = w / 2 + dx, cy = h / 2 + dy;
    for (var y = (cy - radius).floor(); y <= (cy + radius).ceil(); y++) {
      for (var x = (cx - radius).floor(); x <= (cx + radius).ceil(); x++) {
        if ((x - cx) * (x - cx) + (y - cy) * (y - cy) <= radius * radius) b[y * w + x] = 255;
      }
    }
  }
  return b;
}

void main() {
  // f = 960 / tan(33°) ≈ 1478 px; 1° ≈ 25.8 px near the middle.
  test('finds the Moon in the middle, about the size it looks', () {
    final s = findBrightSpot(frame(spots: [(0, 0, 13)]), width: w, height: h, rowStride: w)!;
    expect(s.offAxisDeg, lessThan(0.2));
    expect(s.sizeDeg, closeTo(1.0, 0.15)); // an over-exposed Moon, with glow
  });

  test('says how far off the middle a planet is, whichever side', () {
    for (final (dx, dy) in [(129.0, 0.0), (0.0, -129.0), (-91.0, 91.0)]) {
      final s = findBrightSpot(frame(spots: [(dx, dy, 3)]), width: w, height: h, rowStride: w)!;
      expect(s.offAxisDeg, closeTo(5, 0.2));
      expect(s.sizeDeg, lessThan(0.4));
    }
  });

  test('reads one channel of BGRA frames', () {
    final grey = frame(spots: [(52, 0, 4)]);
    final bgra = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      bgra[i * 4 + 1] = grey[i];
      bgra[i * 4 + 3] = 255;
    }
    final s = findBrightSpot(bgra, width: w, height: h, rowStride: w * 4, pixelStride: 4, offset: 1)!;
    expect(s.offAxisDeg, closeTo(2, 0.2));
  });

  test('nothing in a bright sky, outside the middle, or from one hot pixel', () {
    expect(findBrightSpot(frame(sky: 140, spots: [(0, 0, 10)]), width: w, height: h, rowStride: w), isNull);
    expect(findBrightSpot(frame(spots: [(500, 0, 10)]), width: w, height: h, rowStride: w), isNull);
    expect(findBrightSpot(frame(spots: [(10, 10, 0.5)]), width: w, height: h, rowStride: w), isNull);
    expect(findBrightSpot(frame(), width: w, height: h, rowStride: w), isNull);
  });

  test('two lights alike: no answer, rather than a guess', () {
    expect(findBrightSpot(frame(spots: [(-60, 0, 4), (60, 0, 4)]), width: w, height: h, rowStride: w), isNull);
    // A much brighter one with a faint one by it is fine.
    expect(findBrightSpot(frame(spots: [(-60, 0, 12), (60, 0, 3)]), width: w, height: h, rowStride: w), isNotNull);
  });

  test('a frame too short for its size is refused, not read past', () {
    expect(findBrightSpot(Uint8List(100), width: w, height: h, rowStride: w), isNull);
  });
}
