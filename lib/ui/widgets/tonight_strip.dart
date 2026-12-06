import 'package:material_ui/material_ui.dart';

import '../../domain/plan/tonight_strip.dart';
import '../../domain/weather/cloud_forecast.dart';
import '../kit/event_style.dart';
import '../theme.dart';

/// Tonight at a glance under Home's headline: one thin bar from dusk to
/// dawn, the dark hours deepest, cloud hatched in, a mark for each sight
/// (the one the headline is about brightest) and a dot for now. Words at
/// the ends, never times or degrees: the headline already says when.
class TonightStripBar extends StatelessWidget {
  const TonightStripBar({super.key, required this.strip, required this.now, this.clouds, this.focusId});
  final TonightStrip strip;
  final DateTime now;
  final CloudForecast? clouds;

  /// The sight the headline names, drawn brightest.
  final String? focusId;

  static const _bar = 8.0, _mark = 18.0;

  @override
  Widget build(BuildContext context) {
    final n = strip.sights.length;
    final showNow = strip.covers(now.toUtc());
    return Semantics(
      container: true,
      label: 'Tonight from dusk to dawn: ${n == 0 ? 'nothing passes over' : '$n ${n == 1 ? 'sight' : 'sights'}'}'
          '${showNow ? ', and it\'s ${now.toUtc().isBefore(strip.darkStart) ? 'not dark yet' : 'dark now'}' : ''}',
      excludeSemantics: true,
      child: Column(
        key: const Key('tonight-strip'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _mark,
            child: CustomPaint(painter: _StripPainter(strip, now.toUtc(), clouds, focusId, showNow)),
          ),
          const SizedBox(height: 4),
          // "Now" sits under the dot; near either end it gives way to
          // Dusk/Dawn rather than overlap them.
          LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            final x = strip.at(now.toUtc()) * w;
            final word = now.toUtc().isBefore(strip.darkStart) ? 'Not dark yet' : 'Now';
            const half = 40.0, ends = 44.0;
            final nowFits = showNow && x - half > ends && x + half < w - ends;
            return SizedBox(
              height: 16,
              child: Stack(clipBehavior: Clip.none, children: [
                const Positioned(left: 0, top: 0, child: Text('Dusk', style: _label)),
                const Positioned(right: 0, top: 0, child: Text('Dawn', style: _label)),
                if (nowFits)
                  Positioned(
                    left: x - half,
                    width: half * 2,
                    top: 0,
                    child: Text(word, textAlign: TextAlign.center, maxLines: 1, style: _label.copyWith(color: LookUpColors.white)),
                  ),
              ]),
            );
          }),
        ],
      ),
    );
  }

  static const _label = TextStyle(fontSize: 11, color: LookUpColors.greyDim, fontWeight: FontWeight.w600, letterSpacing: 0.2);
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.s, this.now, this.clouds, this.focusId, this.showNow);
  final TonightStrip s;
  final DateTime now;
  final CloudForecast? clouds;
  final String? focusId;
  final bool showNow;

  @override
  void paint(Canvas canvas, Size size) {
    const h = TonightStripBar._bar;
    final top = (size.height - h) / 2;
    final bar = RRect.fromRectAndRadius(Rect.fromLTWH(0, top, size.width, h), const Radius.circular(h / 2));
    canvas.save();
    canvas.clipRRect(bar);
    // Twilight at the ends, deepest in the middle of the dark hours.
    final a = s.at(s.darkStart), b = s.at(s.darkEnd);
    const dusk = Color(0xFF2A3E72), dark = Color(0xFF0A1024);
    canvas.drawRect(
      bar.outerRect,
      Paint()
        ..shader = LinearGradient(
          colors: const [dusk, dark, dark, dusk],
          stops: [a * 0.6, a + (b - a) * 0.08, b - (b - a) * 0.08, b + (1 - b) * 0.4],
        ).createShader(bar.outerRect),
    );
    // Cloud, an hour at a time: hatched, stronger where it's thicker.
    final c = clouds;
    if (c != null) {
      final stripe = Paint()..strokeWidth = 1.2;
      for (var t = s.from; t.isBefore(s.to); t = t.add(const Duration(hours: 1))) {
        final cover = c.coverAt(t);
        if (cover == null || cover < 50) continue;
        final x0 = s.at(t) * size.width, x1 = s.at(t.add(const Duration(hours: 1))) * size.width;
        final cell = Rect.fromLTRB(x0, top, x1, top + h);
        final k = ((cover - 30) / 60).clamp(0.0, 1.0);
        canvas.drawRect(cell, Paint()..color = LookUpColors.grey.withValues(alpha: 0.14 * k));
        canvas.save();
        canvas.clipRect(cell);
        stripe.color = LookUpColors.grey.withValues(alpha: 0.35 * k);
        for (var x = cell.left - h; x < cell.right; x += 5) {
          canvas.drawLine(Offset(x, top + h), Offset(x + h, top), stripe);
        }
        canvas.restore();
      }
    }
    // What's gone tonight is dimmed.
    if (showNow) {
      final x = s.at(now) * size.width;
      canvas.drawRect(Rect.fromLTRB(0, top, x, top + h), Paint()..color = Colors.black.withValues(alpha: 0.35));
    }
    canvas.restore();

    // A tall mark at each sight's time.
    for (final e in s.sights) {
      final x = s.at(e.start) * size.width;
      final focus = e.id == focusId;
      final colour = eventStyle(e.type, details: e.details).color;
      final gone = showNow && e.end.isBefore(now);
      final alpha = gone ? 0.3 : (focus ? 1.0 : (e.type.pushes ? 0.75 : 0.4));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, size.height / 2), width: focus ? 4 : 3, height: focus ? size.height : size.height * 0.75),
            const Radius.circular(2)),
        Paint()..color = colour.withValues(alpha: alpha),
      );
    }

    // Now: a small white dot with a soft glow.
    if (showNow) {
      final p = Offset(s.at(now) * size.width, size.height / 2);
      canvas.drawCircle(p, 7, Paint()
        ..color = LookUpColors.white.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(p, 4.5, Paint()..color = LookUpColors.white);
      canvas.drawCircle(p, 4.5, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = LookUpColors.night);
    }
  }

  @override
  bool shouldRepaint(_StripPainter o) => o.s != s || o.now != now || o.clouds != clouds || o.focusId != focusId;
}

