/// Pip when the compass has lost north: the character (not the guiding dot,
/// since it can't lead), curious, tracing a figure-8 in the middle of the
/// view so the way to put the compass right is shown, not told. Still
/// under Reduce Motion.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../kit/pip_mark.dart';

class PipLoops extends StatefulWidget {
  const PipLoops({super.key, this.size = 64, this.reach = 70});

  /// Pip's size, and how far either side of the middle the loop goes.
  final double size, reach;

  @override
  State<PipLoops> createState() => _PipLoopsState();
}

class _PipLoopsState extends State<PipLoops> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pip = PipMark(size: widget.size, mood: PipMood.curious);
    return SizedBox(
      width: widget.reach * 2 + widget.size,
      height: widget.reach + widget.size,
      child: AnimatedBuilder(
        animation: _loop,
        child: pip,
        builder: (context, child) {
          // A lemniscate: across and back through the middle, looping above
          // and below.
          final a = _loop.value * 2 * math.pi;
          final x = math.sin(a) * widget.reach;
          final y = math.sin(2 * a) * widget.reach / 2;
          return Stack(children: [Positioned(left: widget.reach + x, top: widget.reach / 2 + y, child: child!)]);
        },
      ),
    );
  }
}
