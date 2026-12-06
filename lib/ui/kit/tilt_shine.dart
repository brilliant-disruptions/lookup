import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Something round you can hold: under the finger it tips towards it and a
/// soft sheen follows, then it settles back flat when let go. For earned
/// patches, so they feel like the real cloth thing. Still with Reduce Motion.
class TiltShine extends StatefulWidget {
  const TiltShine({super.key, required this.child, this.maxTilt = 0.32});
  final Widget child;

  /// Radians at the very edge.
  final double maxTilt;

  @override
  State<TiltShine> createState() => _TiltShineState();
}

class _TiltShineState extends State<TiltShine> {
  /// Where the finger is, -1…1 on each axis; null when not touched.
  Offset? _at;

  void _track(Offset local, Size size) {
    final x = (local.dx / size.width * 2 - 1).clamp(-1.0, 1.0);
    final y = (local.dy / size.height * 2 - 1).clamp(-1.0, 1.0);
    setState(() => _at = Offset(x, y));
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _track(e.localPosition, size),
        onPointerMove: (e) => _track(e.localPosition, size),
        onPointerUp: (_) => setState(() => _at = null),
        onPointerCancel: (_) => setState(() => _at = null),
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _at ?? Offset.zero),
          duration: Duration(milliseconds: _at == null ? 520 : 90),
          curve: _at == null ? Curves.elasticOut : Curves.easeOut,
          builder: (_, v, child) {
            final lit = (v.distance).clamp(0.0, 1.0);
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0016)
                ..rotateX(-v.dy * widget.maxTilt)
                ..rotateY(v.dx * widget.maxTilt),
              child: Stack(fit: StackFit.passthrough, children: [
                child!,
                if (lit > 0.01)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipOval(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(v.dx, v.dy),
                              radius: 0.7,
                              colors: [Colors.white.withValues(alpha: 0.28 * math.min(1, lit * 2)), Colors.white.withValues(alpha: 0)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          },
          child: widget.child,
        ),
      );
    });
  }
}
