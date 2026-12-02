/// One bright light near the middle of a camera frame, against a dark sky:
/// the Moon or a bright planet that someone is pointing at. The camera
/// screens use it to check the compass (see `heading_fix.dart`).
///
/// Only the middle of the frame is looked at, and only how far the light is
/// from the centre, not which way. That's all we need, and it doesn't depend
/// on how the platform turns its camera frames.
///
/// Pure Dart: works on the raw brightness bytes of a frame (the Y plane of a
/// YUV frame, or one channel of BGRA).
library;

import 'dart:math' as math;
import 'dart:typed_data';

class BrightSpot {
  const BrightSpot({required this.offAxisDeg, required this.sizeDeg, required this.pixels});

  /// How far the light is from the middle of the frame.
  final double offAxisDeg;

  /// About how wide it looks (the width of a disc of the same area).
  final double sizeDeg;

  /// How many pixels are saturated in it.
  final int pixels;

  @override
  String toString() => 'BrightSpot(${offAxisDeg.toStringAsFixed(1)}° off, ${sizeDeg.toStringAsFixed(2)}° wide, $pixels px)';
}

/// The single bright light within [cropDeg] of the middle of the frame, or
/// null when there's none, more than one of similar size, or the sky isn't
/// dark (day, dusk, or something lit filling the view).
///
/// [longSideFovDeg] is the field of view along the frame's long side (the
/// preview's height when the phone is upright; 66° as in `projectToScreen`).
/// A pixel is read at `offset + y·rowStride + x·pixelStride`.
BrightSpot? findBrightSpot(
  Uint8List bytes, {
  required int width,
  required int height,
  required int rowStride,
  int pixelStride = 1,
  int offset = 0,
  double longSideFovDeg = 66,
  double cropDeg = 10,
  int darkSky = 70,
  int bright = 230,
  int minPixels = 4,
}) {
  if (width < 16 || height < 16) return null;
  const k = math.pi / 180;
  final f = (math.max(width, height) / 2) / math.tan(longSideFovDeg / 2 * k);
  final radius = math.min(f * math.tan(cropDeg * k), math.min(width, height) / 2 - 1);
  final cx = width / 2, cy = height / 2;
  final x0 = (cx - radius).floor(), x1 = (cx + radius).ceil();
  final y0 = (cy - radius).floor(), y1 = (cy + radius).ceil();
  final last = offset + (height - 1) * rowStride + (width - 1) * pixelStride;
  if (last >= bytes.length) return null;

  // A grid of cells over the crop, at most ~160 a side; each cell remembers
  // its middle pixel (for the sky's brightness) and how many of its pixels
  // are saturated (for the light).
  final cell = math.max(1, ((x1 - x0) / 160).ceil());
  final gw = ((x1 - x0) / cell).ceil(), gh = ((y1 - y0) / cell).ceil();
  final hot = Int32List(gw * gh);
  final hx = Float64List(gw * gh), hy = Float64List(gw * gh);
  final background = <int>[];
  final r2 = radius * radius;
  for (var gy = 0; gy < gh; gy++) {
    for (var gx = 0; gx < gw; gx++) {
      final ax = x0 + gx * cell, ay = y0 + gy * cell;
      final mx = ax + cell ~/ 2, my = ay + cell ~/ 2;
      if ((mx - cx) * (mx - cx) + (my - cy) * (my - cy) > r2) continue;
      background.add(bytes[offset + my * rowStride + mx * pixelStride]);
      var n = 0;
      var sx = 0.0, sy = 0.0;
      for (var y = ay; y < ay + cell && y < height; y++) {
        final row = offset + y * rowStride;
        for (var x = ax; x < ax + cell && x < width; x++) {
          if (bytes[row + x * pixelStride] >= bright) {
            n++;
            sx += x;
            sy += y;
          }
        }
      }
      final i = gy * gw + gx;
      hot[i] = n;
      hx[i] = sx;
      hy[i] = sy;
    }
  }
  if (background.isEmpty) return null;
  background.sort();
  if (background[background.length ~/ 2] > darkSky) return null;

  // Join touching hot cells into lights.
  final seen = Uint8List(gw * gh);
  final lights = <({int pixels, double x, double y})>[];
  final stack = <int>[];
  for (var i = 0; i < hot.length; i++) {
    if (hot[i] == 0 || seen[i] == 1) continue;
    var n = 0;
    var sx = 0.0, sy = 0.0;
    stack.add(i);
    seen[i] = 1;
    while (stack.isNotEmpty) {
      final j = stack.removeLast();
      n += hot[j];
      sx += hx[j];
      sy += hy[j];
      final jx = j % gw, jy = j ~/ gw;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = jx + dx, ny = jy + dy;
          if (nx < 0 || ny < 0 || nx >= gw || ny >= gh) continue;
          final m = ny * gw + nx;
          if (hot[m] == 0 || seen[m] == 1) continue;
          seen[m] = 1;
          stack.add(m);
        }
      }
    }
    lights.add((pixels: n, x: sx / n, y: sy / n));
  }
  if (lights.isEmpty) return null;
  lights.sort((a, b) => b.pixels.compareTo(a.pixels));
  final best = lights.first;
  if (best.pixels < minPixels) return null; // a hot pixel or a faint star
  if (lights.length > 1 && lights[1].pixels * 2 >= best.pixels) return null; // which one?
  final off = math.sqrt((best.x - cx) * (best.x - cx) + (best.y - cy) * (best.y - cy));
  return BrightSpot(
    offAxisDeg: math.atan(off / f) / k,
    sizeDeg: math.atan(2 * math.sqrt(best.pixels / math.pi) / f) / k,
    pixels: best.pixels,
  );
}
