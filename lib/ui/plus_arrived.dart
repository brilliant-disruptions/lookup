/// "LookUp+ is on": the moment after the store says yes. A reward reveal:
/// soft rays turn behind an amazed Pip, the words rise in, and the sheet
/// takes them back to where they were on its own a moment later (or at the
/// button). Never shown before a purchase, never a pitch: it's the thank-you.
/// Reduce Motion keeps the rays still.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'kit/kit.dart';
import 'theme.dart';

/// How long the reveal stays before going back by itself.
const plusArrivedStay = Duration(milliseconds: 2800);

class PlusArrived extends StatefulWidget {
  const PlusArrived({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<PlusArrived> createState() => _PlusArrivedState();
}

class _PlusArrivedState extends State<PlusArrived> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  late final Timer _leave;
  bool _gone = false;

  void _done() {
    if (_gone || !mounted) return;
    _gone = true;
    widget.onDone();
  }

  @override
  void initState() {
    super.initState();
    _leave = Timer(plusArrivedStay, _done);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && !_spin.isAnimating) _spin.repeat();
  }

  @override
  void dispose() {
    _leave.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Padding(
      key: const Key('plus-arrived'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 220,
          child: Stack(alignment: Alignment.center, children: [
            // The rays open out as it arrives, then turn slowly.
            TweenAnimationBuilder<double>(
              tween: Tween(begin: still ? 1 : 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutBack,
              builder: (context, open, _) => AnimatedBuilder(
                animation: _spin,
                builder: (context, _) => CustomPaint(
                  size: const Size.square(220),
                  painter: _Rays(turn: _spin.value, open: open.clamp(0.0, 1.2)),
                ),
              ),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: still ? 1 : 0.4, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (context, s, child) => Transform.scale(scale: s, child: child),
              child: const PipMark(size: 96, mood: PipMood.amazed),
            ),
          ]),
        ),
        Rise(index: 2, child: Text('LookUp+ is on', textAlign: TextAlign.center, style: display(28, weight: FontWeight.w700))),
        const SizedBox(height: 6),
        Rise(
          index: 4,
          child: const Text(
            'Pip will tap you for everything up there.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: LookUpColors.grey, height: 1.4),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(key: const Key('plus-arrived-done'), onPressed: _done, child: const Text('Back to the sky')),
      ]),
    );
  }
}

/// Soft gold and blue rays from the middle, fading out to the edge.
class _Rays extends CustomPainter {
  _Rays({required this.turn, required this.open});
  final double turn, open;

  static const _count = 14;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 * open;
    if (r <= 0) return;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(turn * 2 * math.pi);
    final shader = RadialGradient(colors: [
      LookUpColors.gold.withValues(alpha: 0.55),
      LookUpColors.blue.withValues(alpha: 0.18),
      Colors.transparent,
    ], stops: const [0.15, 0.6, 1]).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
    final paint = Paint()..shader = shader;
    const half = math.pi / _count * 0.42;
    for (var i = 0; i < _count; i++) {
      final a = i * 2 * math.pi / _count;
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(math.cos(a - half) * r, math.sin(a - half) * r)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), a - half, half * 2, false)
        ..close();
      canvas.drawPath(path, paint);
    }
    // A glow behind Pip.
    canvas.drawCircle(
      Offset.zero,
      r * 0.42,
      Paint()
        ..shader = RadialGradient(colors: [LookUpColors.gold.withValues(alpha: 0.35), Colors.transparent])
            .createShader(Rect.fromCircle(center: Offset.zero, radius: r * 0.42)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Rays old) => old.turn != turn || old.open != open;
}
