/// Camera mode for the sky finder: the live camera with the pass drawn over
/// the real sky. Phone compasses are good to ~5–10°, so the path is a guide
/// to "that bit of sky", not a reticle to trust to the pixel.
library;

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/finder/pointing.dart';
import '../domain/sky/catalog.dart';
import '../domain/sky/direction.dart';
import '../domain/sky/figures.dart';
import 'format.dart';
import 'sky/constellation_glow.dart';
import 'sky/figure_art.dart';
import 'theme.dart';

/// Back camera, filling the screen (cropped to cover, never letterboxed).
/// What [CameraBackdrop] says when camera access has been refused.
const cameraOffMessage = 'Camera access is off, so Pip can\'t take a picture.';

/// Says why the camera didn't start. When it's because access was refused,
/// with the way to turn it on: without the camera nothing can be caught, so
/// "turn it on in Settings" needs a button that goes there.
void showCameraTrouble(BuildContext context, String message, {required Future<void> Function() openSettings}) {
  final off = message == cameraOffMessage;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: Duration(seconds: off ? 10 : 4),
      action: off ? SnackBarAction(label: 'Open Settings', onPressed: openSettings) : null,
    ));
}

/// The brightness bytes of one camera frame, as `findBrightSpot` reads
/// them: a pixel is at `offset + y·rowStride + x·pixelStride`.
typedef LumaFrame = ({Uint8List bytes, int width, int height, int rowStride, int pixelStride, int offset});

class CameraBackdrop extends StatefulWidget {
  const CameraBackdrop({super.key, required this.onError, required this.onHeight, this.onFrame});
  final void Function(String message) onError;

  /// Given a frame about three times a second while set (the sky camera
  /// uses it to check the compass against the Moon and bright planets).
  final void Function(LumaFrame frame)? onFrame;

  /// Reports the on-screen height of the full camera frame, which is what
  /// the field of view maps to.
  final void Function(double height) onHeight;

  @override
  State<CameraBackdrop> createState() => CameraBackdropState();
}

class CameraBackdropState extends State<CameraBackdrop> with WidgetsBindingObserver {
  CameraController? _c;

  /// A still from the camera as it's pointing now (JPEG), or null when the
  /// camera isn't running or the shot failed.
  Future<Uint8List?> takePicture() async {
    final c = _c;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) return null;
    // Some phones won't take a picture while frames are streaming.
    final streaming = c.value.isStreamingImages;
    try {
      if (streaming) await c.stopImageStream();
      return await (await c.takePicture()).readAsBytes();
    } catch (_) {
      return null;
    } finally {
      if (streaming && identical(_c, c)) unawaited(_stream(c));
    }
  }

  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);

  /// Hands [CameraBackdrop.onFrame] a frame every 300 ms or so; the rest are
  /// let go at once.
  Future<void> _stream(CameraController c) async {
    if (widget.onFrame == null || c.value.isStreamingImages) return;
    try {
      await c.startImageStream((img) {
        final now = DateTime.now();
        if (now.difference(_lastFrame) < const Duration(milliseconds: 300)) return;
        _lastFrame = now;
        final f = _luma(img);
        if (f != null) widget.onFrame?.call(f);
      });
    } catch (_) {
      // No frames: the compass check still runs without them.
    }
  }

  /// The Y plane (Android, YUV) or the green of BGRA (iPhone).
  static LumaFrame? _luma(CameraImage img) {
    if (img.planes.isEmpty) return null;
    final p = img.planes.first;
    return switch (img.format.group) {
      ImageFormatGroup.bgra8888 => (bytes: p.bytes, width: img.width, height: img.height, rowStride: p.bytesPerRow, pixelStride: 4, offset: 1),
      ImageFormatGroup.yuv420 || ImageFormatGroup.nv21 =>
        (bytes: p.bytes, width: img.width, height: img.height, rowStride: p.bytesPerRow, pixelStride: p.bytesPerPixel ?? 1, offset: 0),
      _ => null,
    };
  }

  static ImageFormatGroup get _format {
    try {
      return Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420;
    } catch (_) {
      return ImageFormatGroup.unknown;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    try {
      final cams = await availableCameras();
      final back = cams.where((c) => c.lensDirection == CameraLensDirection.back).firstOrNull;
      if (back == null) {
        widget.onError('No back camera on this device.');
        return;
      }
      final c = CameraController(back, ResolutionPreset.high, enableAudio: false, imageFormatGroup: _format);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
      unawaited(_stream(c));
    } on CameraException catch (e) {
      widget.onError(e.code.contains('Denied') ? cameraOffMessage : 'The camera didn\'t start.');
    } catch (_) {
      widget.onError('The camera didn\'t start.');
    } finally {
      _starting = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final c = _c;
      if (c == null) return;
      _c = null;
      unawaited(c.dispose());
    } else if (state == AppLifecycleState.resumed) {
      // _c is null after an inactive, so don't bail on it; and never start
      // a second controller while one is already coming up.
      if (_c == null && !_starting) unawaited(_start());
    }
  }

  bool _starting = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_c?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return const ColoredBox(color: Colors.black);
    final size = c.value.previewSize!; // landscape: width > height
    return LayoutBuilder(builder: (context, box) {
      // Portrait frame is (size.height × size.width); scale to cover the box.
      final scale = [box.maxWidth / size.height, box.maxHeight / size.width].reduce((a, b) => a > b ? a : b);
      widget.onHeight(size.width * scale);
      return ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: SizedBox(width: size.height * scale, height: size.width * scale, child: CameraPreview(c)),
        ),
      );
    });
  }
}

/// A pass drawn over the camera: its track with minute marks and, while
/// it's up, where it is now.
typedef OverlayTrack = ({String label, List<({DateTime t, SkyDir d})> path, SkyDir? now, Color color});

/// A planet, the Moon or a showpiece, labelled where it sits.
typedef OverlayMark = ({String label, SkyDir d, bool bright});

/// The pass's track with minute marks, where it is now, the target ring
/// and the horizon's compass points, all projected onto the camera view.
/// Clouds, roofs and trees don't hide any of it.
class SkyOverlayPainter extends CustomPainter {
  SkyOverlayPainter({
    required this.r,
    required this.declinationDeg,
    this.target,
    this.targetLabel,
    this.path = const [],
    required this.now,
    this.onTarget = false,
    required this.previewHeightPx,
    this.labelStyle = const TextStyle(),
    this.catalog,
    this.latDeg = 0,
    this.lonDeg = 0,
    this.tracks = const [],
    this.marks = const [],
    this.art,
    this.glow,
    this.onSpotlit,
    this.twinkle,
  }) : super(repaint: Listenable.merge([glow, twinkle]));

  /// Everything else up there, for the whole-sky camera view.
  final List<OverlayTrack> tracks;
  final List<OverlayMark> marks;

  /// When set, the real stars and constellation figures are drawn too.
  final SkyCatalog? catalog;
  final double latDeg, lonDeg;

  /// Constellation pictures behind the lines; null when they're turned off.
  final FigureArt? art;

  /// How lit each picture is, 0 (faint) to 1, as it fades; without it the
  /// spotlit picture is simply lit.
  final ValueListenable<Map<String, double>>? glow;

  /// Told which picture is in the middle (null for none) on every paint, so
  /// the owner can fade it up and the last one down.
  final void Function(String? id)? onSpotlit;

  /// Seconds on a running clock, for the lit constellation's stars to
  /// twinkle by; null keeps them steady (reduced motion, tests).
  final ValueListenable<double>? twinkle;

  /// Base style for labels (the app's font; colour and size are set here).
  final TextStyle labelStyle;
  final List<double> r;
  final double declinationDeg;

  /// The one thing being found, ringed, with its name above the ring.
  final SkyDir? target;
  final String? targetLabel;
  final List<({DateTime t, SkyDir d})> path;
  final DateTime now;
  final bool onTarget;
  final double previewHeightPx;

  /// The spotlit picture's tint, and everyone else's.
  static const _figureLit = Color(0x59B8CCFF), _figureDim = Color(0x0FB8CCFF);

  /// The picture in the middle of the view, judged by its anchor stars as on
  /// the Sky tab: the centre must be on (or near) its anchor triangle, and
  /// where triangles overlap the one centred nearer wins. Null when the
  /// middle is between constellations.
  static ConstellationFigure? spotlitFigure(Size size, List<(ConstellationFigure, List<Offset>)> placed) {
    final mid = size.center(Offset.zero);
    ConstellationFigure? best;
    var bestD = size.width * 0.22, bestC = double.infinity;
    for (final (f, tri) in placed) {
      final d = distanceToTriangle((mid.dx, mid.dy), [for (final o in tri) (o.dx, o.dy)]);
      final c = ((tri[0] + tri[1] + tri[2]) / 3 - mid).distance;
      if (d < bestD || (d == bestD && c < bestC)) {
        bestD = d;
        bestC = c;
        best = f;
      }
    }
    return best;
  }

  Offset? _at(Size size, SkyDir d) {
    final p = projectToScreen(r, d, declinationDeg: declinationDeg, previewHeightPx: previewHeightPx);
    return p == null ? null : size.center(Offset(p.x, p.y));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scrim = Paint()..color = Colors.black.withValues(alpha: 0.18);
    canvas.drawRect(Offset.zero & size, scrim);

    // The real sky behind it: constellation figures and the brighter stars.
    final cat = catalog;
    if (cat != null) {
      final lineColor = LookUpColors.blue.withValues(alpha: 0.45);
      Offset? eq(double ra, double dec) {
        final h = cat.place(ra, dec, now, latDeg, lonDeg);
        return _at(size, SkyDir(h.azimuthDeg, h.altitudeDeg));
      }

      // Pictures under their lines, each placed by its three anchor stars.
      // Grey on black, so adding them leaves only the drawing. Only the one
      // in the middle of the view shows properly; the rest are a whisper, so
      // overlapping pictures don't blur into each other.
      final shine = <String, double>{}; // constellation id -> how lit, eased
      var back = 1.0; // the rest of the sky steps back while one is lit
      if (art case final art?) {
        final placed = <(ConstellationFigure, List<Offset>)>[];
        for (final f in art.figures) {
          final to = [for (final a in f.anchors) eq(a.raDeg, a.decDeg)];
          if (to.any((o) => o == null)) continue;
          final pts = to.cast<Offset>();
          if (pts.any((o) => (o - pts.first).distance > size.width)) continue;
          placed.add((f, pts));
        }
        final lit = spotlitFigure(size, placed);
        onSpotlit?.call(lit?.id);
        final levels = glow?.value;
        back = skyRecede(levels == null
            ? (lit == null ? 0 : 1)
            : levels.values.fold(0.0, (m, v) => max(m, Curves.easeInOut.transform(v))));
        final dim = _figureDim.withValues(alpha: _figureDim.a * back);
        for (final (f, pts) in placed) {
          final t = levels == null ? (f == lit ? 1.0 : 0.0) : Curves.easeInOut.transform(levels[f.id] ?? 0);
          if (t > 0) shine[f.id] = t;
          final m = affineFrom3([for (final a in f.anchors) (a.x, a.y)], [for (final o in pts) (o.dx, o.dy)]);
          final img = m == null ? null : art.image(f);
          if (m == null || img == null) continue;
          final (a, b, c, d, e, g) = m;
          canvas.save();
          canvas.transform(Matrix4(a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, g, 0, 1).storage);
          canvas.scale(f.width / img.width, f.height / img.height);
          paintFigure(canvas, img, Color.lerp(dim, _figureLit, t)!, t);
          canvas.restore();
        }
      }

      final lines = Paint()
        ..color = lineColor.withValues(alpha: lineColor.a * back)
        ..strokeWidth = 1.2;
      // Plain constellation names wait until the lit one is placed.
      final plainNames = <(String, Offset)>[];
      for (final con in cat.constellations) {
        if (shine.containsKey(con.id)) continue; // drawn lit, below
        for (final seg in con.lines) {
          Offset? prev;
          for (final (ra, dec) in seg) {
            final o = eq(ra, dec);
            if (o != null && prev != null && (o - prev).distance < size.width) canvas.drawLine(prev, o, lines);
            prev = o;
          }
        }
        if (con.rank == 1) {
          final o = eq(con.centerRaDeg, con.centerDecDeg);
          if (o != null) plainNames.add((con.name, o));
        }
      }
      // Planets and the Moon (drawn below) keep their names where they are;
      // star and constellation names step around them and their discs.
      final markRects = [
        for (final m in marks)
          if (_at(size, m.d) case final o?) ...[
            Rect.fromCircle(center: o, radius: 10),
            Rect.fromCenter(center: o + const Offset(0, 18), width: _measureLabel(m.label, 12).width, height: 16),
          ],
      ];
      final dot = Paint()..color = Colors.white.withValues(alpha: back);
      final starNames = <({String name, Offset star, Size size})>[];
      for (final st in cat.stars) {
        if (st.mag > 4) break; // brightest first
        final o = eq(st.raDeg, st.decDeg);
        if (o == null) continue;
        canvas.drawCircle(o, (3.0 - 0.5 * st.mag).clamp(0.8, 3.6), dot);
        if (st.name != null && st.mag < 1.5) starNames.add((name: st.name!, star: o, size: _measureLabel(st.name!, 10)));
      }
      final starTaken = [...markRects];
      for (final n in placeStarNames(starNames, starTaken)) {
        _label(canvas, n.name, n.at, Colors.white70, 10);
      }
      final starRects = starTaken.skip(markRects.length).toList();

      // The lit constellation over everything: glowing lines, its stars
      // brought forward, gently twinkling.
      final litNames = <Rect>[];
      for (final con in cat.constellations) {
        final t = shine[con.id] ?? 0;
        if (t == 0) continue;
        final shape = [
          for (final seg in con.lines)
            [
              for (final (ra, dec) in seg)
                (
                  at: eq(ra, dec),
                  ra: ra,
                  dec: dec,
                  star: cat.starAt(ra, dec),
                  altDeg: cat.place(ra, dec, now, latDeg, lonDeg).altitudeDeg,
                ),
            ],
        ];
        final at = paintLitConstellation(canvas, shape,
            t: t,
            base: lineColor,
            maxJump: size.width,
            secs: twinkle?.value,
            name: con.name,
            nameStyle: labelStyle.copyWith(
                color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, shadows: const [Shadow(blurRadius: 4, color: Colors.black)]),
            bounds: Offset.zero & size);
        if (at != null) litNames.add(at);
      }
      final taken = [...litNames, ...markRects, ...starRects];
      for (final (name, o) in plainNames) {
        final at = placeLabel(o, _measureLabel(name, 11), taken);
        if (at != null) _label(canvas, name, at, Colors.white.withValues(alpha: 0.55), 11);
      }
    }

    // Horizon and compass points.
    final horizon = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    Offset? prev;
    for (var az = 0; az <= 360; az += 5) {
      final p = _at(size, SkyDir(az.toDouble(), 0));
      if (p != null && prev != null && (p - prev).distance < size.width) canvas.drawLine(prev, p, horizon);
      prev = p;
    }
    for (final az in const [0, 45, 90, 135, 180, 225, 270, 315]) {
      final p = _at(size, SkyDir(az.toDouble(), 0));
      if (p == null) continue;
      _label(canvas, compassAbbrev(az.toDouble()), p + const Offset(0, 12), Colors.white.withValues(alpha: 0.8), 13);
    }

    // Planets, the Moon and showpieces.
    for (final m in marks) {
      final o = _at(size, m.d);
      if (o == null) continue;
      if (m.bright) {
        canvas.drawCircle(
            o,
            10,
            Paint()
              ..color = LookUpColors.gold.withValues(alpha: 0.45)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
        canvas.drawCircle(o, 4.5, Paint()..color = const Color(0xFFFFF2C8));
      } else {
        canvas.drawCircle(
            o,
            6,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = Colors.white70);
      }
      _label(canvas, m.label, o + const Offset(0, 18), Colors.white, 12);
    }

    // The passes: past part dim, future part bright, minute ticks with
    // times, and a dot where each one is now.
    // The target ring and its name (drawn last, on top) keep the minute
    // times off them: a time steps below its tick, or waits.
    final ringAt = this.target == null ? null : _at(size, this.target!);
    final keepClear = <Rect>[
      if (ringAt != null) Rect.fromCircle(center: ringAt, radius: 28),
      if (ringAt != null && targetLabel != null)
        Rect.fromCenter(center: ringAt + const Offset(0, -40), width: _measureLabel(targetLabel!, 13).width, height: 18),
    ];
    _paintPath(canvas, size, path, LookUpColors.blue, keepClear);
    for (final tr in tracks) {
      _paintPath(canvas, size, tr.path, tr.color, keepClear);
      final first = tr.path.map((p) => _at(size, p.d)).nonNulls.firstOrNull;
      final live = tr.now == null ? null : _at(size, tr.now!);
      if (live != null) {
        canvas.drawCircle(live, 16, Paint()..color = tr.color.withValues(alpha: 0.35));
        canvas.drawCircle(live, 6, Paint()..color = Colors.white);
        _label(canvas, '${tr.label} · now', live + const Offset(0, -28), Colors.white, 13);
      } else if (first != null) {
        _label(canvas, tr.label, first + const Offset(0, 18), tr.color, 12);
      }
    }

    // Target: where it is now (or will appear).
    final target = this.target;
    final t = target == null ? null : _at(size, target);
    if (t != null) {
      canvas.drawCircle(t, 26, Paint()..color = LookUpColors.blue.withValues(alpha: 0.25));
      canvas.drawCircle(t, 26,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = onTarget ? 3 : 2
            ..color = onTarget ? LookUpColors.blue : Colors.white);
      canvas.drawCircle(t, 6, Paint()..color = Colors.white);
      if (targetLabel case final l?) _label(canvas, l, t + const Offset(0, -40), Colors.white, 13);
    }

    // No centre crosshair: Pip is what shows the way.
  }

  void _paintPath(Canvas canvas, Size size, List<({DateTime t, SkyDir d})> path, Color color, List<Rect> keepClear) {
    if (path.length < 2) return;
    final past = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final ahead = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < path.length; i++) {
      final a = _at(size, path[i - 1].d), b = _at(size, path[i].d);
      if (a == null || b == null || (b - a).distance > size.width) continue;
      canvas.drawLine(a, b, path[i].t.isBefore(now) ? past : ahead);
    }
    int? lastMinute;
    for (final p in path) {
      final minute = p.t.toLocal().minute;
      if (minute == lastMinute) continue;
      lastMinute = minute;
      final o = _at(size, p.d);
      if (o == null) continue;
      canvas.drawCircle(o, 3.5, Paint()..color = Colors.white);
      final words = fmtTime(p.t);
      final spot = _firstClearSpot([o + const Offset(0, -16), o + const Offset(0, 16)], _measureLabel(words, 11), keepClear);
      if (spot != null) _label(canvas, words, spot, Colors.white, 11);
    }
  }

  Size _measureLabel(String text, double size) => (TextPainter(
        text: TextSpan(text: text, style: labelStyle.copyWith(fontSize: size, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout())
          .size;

  /// The first of [spots] where a label of [size] stays clear of [taken]
  /// (and is then added to it); null when none is.
  static Offset? _firstClearSpot(List<Offset> spots, Size size, List<Rect> taken) {
    for (final o in spots) {
      if (labelClashes(o, size, taken)) continue;
      taken.add(Rect.fromCenter(center: o, width: size.width, height: size.height));
      return o;
    }
    return null;
  }

  void _label(Canvas canvas, String text, Offset at, Color color, double size) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: labelStyle.copyWith(color: color, fontSize: size, fontWeight: FontWeight.w600,
            shadows: const [Shadow(blurRadius: 4, color: Colors.black)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(SkyOverlayPainter o) => true;
}
