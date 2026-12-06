import '../models/sky_event.dart';
import '../sky/sun.dart';

/// Tonight as one thin bar on Home: a little of the evening either side,
/// the dark hours in between, each sight as a mark and where "now" falls.
/// Words only on screen ("Dusk", "Dawn"); no times or degrees.
class TonightStrip {
  const TonightStrip({required this.from, required this.to, required this.darkStart, required this.darkEnd, required this.sights});

  /// What the bar spans: a little before dark to a little after.
  final DateTime from, to;

  /// When it's dark enough to look (sun 6° down).
  final DateTime darkStart, darkEnd;

  /// The sights that start inside the bar, in time order.
  final List<SkyEvent> sights;

  /// Twilight shown either side of the dark hours.
  static const margin = Duration(minutes: 50);

  /// Where [t] falls along the bar, 0 to 1 (clamped).
  double at(DateTime t) {
    final span = to.difference(from).inSeconds;
    return (t.difference(from).inSeconds / span).clamp(0.0, 1.0);
  }

  bool covers(DateTime t) => !t.isBefore(from) && !t.isAfter(to);
}

/// The night [now] is in, or the next one if it's day. Null where it never
/// gets dark (polar summer): no bar then.
TonightStrip? tonightStrip({required DateTime now, required double lat, required double lon, required List<SkyEvent> events}) {
  final t = now.toUtc();
  ({DateTime start, DateTime end})? w;
  if (isDark(t, lat, lon)) {
    // Already dark: walk back to this evening's dusk, so the bar is the
    // whole night and "now" sits partway along it.
    var s = t;
    final limit = t.subtract(const Duration(hours: 20));
    while (s.isAfter(limit) && isDark(s.subtract(const Duration(minutes: 5)), lat, lon)) {
      s = s.subtract(const Duration(minutes: 5));
    }
    final rest = nextDarkWindow(t, lat, lon, within: const Duration(hours: 24), step: const Duration(minutes: 5));
    if (rest == null) return null;
    w = (start: s, end: rest.end);
  } else {
    w = nextDarkWindow(t, lat, lon, within: const Duration(hours: 30), step: const Duration(minutes: 5));
  }
  if (w == null) return null;
  final from = w.start.subtract(TonightStrip.margin), to = w.end.add(TonightStrip.margin);
  final sights = [
    for (final e in events)
      if (!e.start.isBefore(from) && !e.start.isAfter(to)) e
  ]..sort((a, b) => a.start.compareTo(b.start));
  return TonightStrip(from: from, to: to, darkStart: w.start, darkEnd: w.end, sights: sights);
}
