import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Clouds over [child] that the finger rubs away, like clearing a patch of
/// sky. Once [clearAt] of it is wiped the rest parts on its own and
/// [onRevealed] runs. A tap (or a screen reader's activate) reveals it
/// straight away, so nobody is ever stuck behind it; with Reduce Motion the
/// clouds just fade.
///
/// Only for something already kept (a secret patch already earned): it
/// never gates a catch.
class CloudWipe extends StatefulWidget {
  const CloudWipe({
    super.key,
    required this.size,
    required this.child,
    this.onRevealed,
    this.clearAt = 0.45,
    this.semanticLabel = 'Clear the clouds',
  });

  final double size;

  /// What's under the clouds: rubbing shows bits of it.
  final Widget child;
  final VoidCallback? onRevealed;

  /// How much of the circle has to be wiped before the rest goes by itself.
  final double clearAt;
  final String semanticLabel;

  @override
  State<CloudWipe> createState() => CloudWipeState();
}

class CloudWipeState extends State<CloudWipe> with SingleTickerProviderStateMixin {
  static const _grid = 14;
  late final AnimationController _part = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  final _strokes = <List<Offset>>[];
  final _cleared = <int>{};
  late final List<_Puff> _puffs = _Puff.field(widget.size);
  bool _revealed = false;
  bool _moved = false;
  int _lastTick = 0;

  bool get revealed => _revealed;

  /// How much of the circle is wiped, 0 to 1.
  double get cleared => _cleared.length / _cells;
  late final int _cells = () {
    var n = 0;
    for (var j = 0; j < _grid; j++) {
      for (var i = 0; i < _grid; i++) {
        if (_inside(i, j)) n++;
      }
    }
    return n;
  }();

  double get _brush => widget.size * 0.17;

  bool _inside(int i, int j) {
    final c = widget.size / _grid;
    final r = widget.size / 2;
    return (Offset((i + 0.5) * c, (j + 0.5) * c) - Offset(r, r)).distance <= r - c * 0.3;
  }

  /// Marks the cells the brush passes over from [a] to [b].
  void _wipe(Offset a, Offset b) {
    final c = widget.size / _grid;
    final steps = math.max(1, ((b - a).distance / (_brush / 2)).ceil());
    for (var k = 0; k <= steps; k++) {
      final p = Offset.lerp(a, b, k / steps)!;
      for (var j = 0; j < _grid; j++) {
        for (var i = 0; i < _grid; i++) {
          if (!_inside(i, j)) continue;
          if ((Offset((i + 0.5) * c, (j + 0.5) * c) - p).distance <= _brush) _cleared.add(j * _grid + i);
        }
      }
    }
    if (_cleared.length - _lastTick >= 6) {
      _lastTick = _cleared.length;
      HapticFeedback.selectionClick();
    }
  }

  void _down(Offset p) {
    if (_revealed) return;
    _moved = false;
    setState(() => _strokes.add([p]));
    _wipe(p, p);
  }

  void _move(Offset q) {
    if (_revealed || _strokes.isEmpty) return;
    final from = _strokes.last.last;
    if ((q - _strokes.last.first).distance > 6) _moved = true;
    setState(() => _strokes.last.add(q));
    _wipe(from, q);
    if (cleared >= widget.clearAt) reveal();
  }

  void _up() {
    // A tap with no rub opens it too.
    if (!_moved || cleared >= widget.clearAt) reveal();
  }

  void reveal() {
    if (_revealed) return;
    setState(() => _revealed = true);
    HapticFeedback.lightImpact();
    _part.forward();
    widget.onRevealed?.call();
  }

  @override
  void dispose() {
    _part.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final s = widget.size;
    final clouds = AnimatedBuilder(
      animation: _part,
      builder: (_, _) => CustomPaint(
        size: Size.square(s),
        painter: _CloudPainter(puffs: _puffs, strokes: _strokes, brush: _brush, part: _part.value, drift: !still),
      ),
    );
    return Semantics(
      button: !_revealed,
      label: _revealed ? null : widget.semanticLabel,
      onTap: _revealed ? null : reveal,
      child: SizedBox.square(
        dimension: s,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ExcludeSemantics(excluding: !_revealed, child: widget.child),
            if (!_revealed || _part.isAnimating || _part.value < 1)
              IgnorePointer(
                ignoring: _revealed,
                child: still
                    ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: reveal, child: clouds)
                    // Claims the finger on touch, so rubbing never scrolls the page.
                    : RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        gestures: {
                          _RubRecognizer: GestureRecognizerFactoryWithHandlers<_RubRecognizer>(
                            () => _RubRecognizer(debugOwner: this),
                            (r) => r
                              ..onDown = _down
                              ..onMove = _move
                              ..onUp = _up,
                          ),
                        },
                        child: clouds,
                      ),
              ),
            if (!_revealed && _strokes.isEmpty)
              IgnorePointer(child: Icon(Icons.swipe_rounded, size: s * 0.2, color: Colors.white.withValues(alpha: 0.85))),
          ],
        ),
      ),
    );
  }
}

/// Takes the finger as soon as it touches, so the page under the clouds
/// never scrolls while someone is rubbing.
class _RubRecognizer extends OneSequenceGestureRecognizer {
  _RubRecognizer({super.debugOwner});
  ValueChanged<Offset>? onDown, onMove;
  VoidCallback? onUp;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
    onDown?.call(event.localPosition);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      onMove?.call(event.localPosition);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (event is PointerUpEvent) onUp?.call();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'rub';
}

class _Puff {
  const _Puff(this.c, this.r, this.shade);
  final Offset c;
  final double r;
  final double shade;

  /// A fixed field of puffs (seeded, so screenshots are stable), lighter
  /// towards the top like lit cloud tops.
  static List<_Puff> field(double s) {
    final rnd = math.Random(7);
    final out = [
      for (var k = 0; k < 34; k++)
        _Puff(Offset(rnd.nextDouble() * s, rnd.nextDouble() * s), s * (0.12 + rnd.nextDouble() * 0.16), rnd.nextDouble()),
    ];
    out.sort((a, b) => a.c.dy.compareTo(b.c.dy));
    return out;
  }
}

const _cloudBase = Color(0xFF3A4566);
const _cloudLit = Color(0xFF9AA6C6);

/// A round patch of cloud filling [size]; [out] drifts the puffs apart.
void _drawClouds(Canvas canvas, Size size, List<_Puff> puffs, double out) {
  final center = size.center(Offset.zero);
  final r = size.width / 2;
  canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: r)));
  canvas.drawCircle(center, r, Paint()..color = _cloudBase);
  for (final p in puffs) {
    final c = p.c + (p.c - center) * out * 0.9;
    final t = (1 - p.c.dy / size.height) * 0.6 + p.shade * 0.4;
    canvas.drawCircle(c, p.r * (1 + out * 0.3), Paint()
      ..color = Color.lerp(_cloudBase, _cloudLit, t)!
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width / 70));
  }
}

/// The same clouds, still, over a circle in [rect]: what a secret not yet
/// found looks like anywhere in the app.
void paintCloudDisc(Canvas canvas, Rect rect) {
  canvas.save();
  canvas.translate(rect.left, rect.top);
  _drawClouds(canvas, rect.size, _Puff.field(rect.width), 0);
  canvas.restore();
}

class _CloudPainter extends CustomPainter {
  _CloudPainter({required this.puffs, required this.strokes, required this.brush, required this.part, required this.drift});
  final List<_Puff> puffs;
  final List<List<Offset>> strokes;
  final double brush;
  final double part;
  final bool drift;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = 1 - Curves.easeIn.transform(part);
    if (fade <= 0) return;
    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: fade));
    _drawClouds(canvas, size, puffs, drift ? Curves.easeOutCubic.transform(part) : 0.0);
    final rub = Paint()
      // dstOut, not clear: Impeller clears a blurred stroke's whole bounds.
      ..blendMode = BlendMode.dstOut
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = brush * 2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    for (final s in strokes) {
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (final q in s.skip(1)) {
        path.lineTo(q.dx, q.dy);
      }
      if (s.length == 1) path.lineTo(s.first.dx + 0.1, s.first.dy);
      canvas.drawPath(path, rub);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CloudPainter old) => true;
}
