/// What Pip got ready, said back to them at the end of setting up and
/// before the one-time offer: "the effort on screen is built from your own
/// answers, so it can only be for you". Every line comes from what they
/// picked and their own sky. Never a made-up number: a count that is zero
/// says so, and anything we can't know is left out.
library;

import '../models/settings.dart';
import '../models/sky_event.dart';
import '../scheduling/alert_planner.dart';
import '../sky/visibility.dart';

class SkyReady {
  const SkyReady({
    required this.wantsStation,
    required this.passesThisWeek,
    required this.kinds,
    required this.next,
    required this.darkness,
  });

  /// They left the space station switched on.
  final bool wantsStation;

  /// Space station passes from now to a week out (only counted if wanted).
  final int passesThisWeek;

  /// How many of the kinds on "What should Pip tell you about?" are on.
  final int kinds;

  /// The first sight still to come that they'd be told about on their plan.
  final SkyEvent? next;

  /// How dark their sky is, from the night-lights map (null: not known).
  final SkyDarkness? darkness;

  /// How many lines Pip has to say (the page shows one row per line).
  int get lines => (wantsStation ? 1 : 0) + 1 + (darkness == null ? 0 : 1) + (next == null ? 0 : 1);

  static SkyReady of({
    required List<SkyEvent> events,
    required LookUpSettings settings,
    required DateTime now,
    SkyDarkness? darkness,
  }) {
    final week = now.add(const Duration(days: 7));
    final passes = settings.issEnabled
        ? events.where((e) => e.type == SkyEventType.iss && e.start.isAfter(now) && e.start.isBefore(week)).length
        : 0;
    final next = events
        .where((e) =>
            e.type.pushes &&
            e.start.isAfter(now) &&
            AlertPlanner.typeEnabled(e.type, settings) &&
            (settings.isPlus || !e.plusOnly))
        .fold<SkyEvent?>(null, (a, e) => a == null || e.start.isBefore(a.start) ? e : a);
    // The same six switches as the pick page.
    final kinds = [
      settings.issEnabled,
      settings.meteorsEnabled,
      settings.eclipsesEnabled && settings.moonriseEnabled,
      settings.pairingsEnabled,
      settings.starlinkEnabled,
      settings.auroraEnabled,
    ].where((on) => on).length;
    return SkyReady(
      wantsStation: settings.issEnabled,
      passesThisWeek: passes,
      kinds: kinds,
      next: next,
      darkness: darkness,
    );
  }
}
