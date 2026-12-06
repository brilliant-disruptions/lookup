/// The order the Log shows things in: what you've got first, then what's
/// coming soonest, then the rest. Nothing here sends anything.
library;

import '../models/sky_event.dart';
import 'checklist.dart';
import 'next_chance.dart';
import 'sky_log.dart';

/// The soonest coming event of a kind on the checklist, for one that's an
/// event (a pass, a shower, an eclipse). Things found on the sky map (the
/// Moon, planets) have no event; the screen says when they're up tonight.
SkyEvent? kindChance(ChecklistItem i, Iterable<SkyEvent> upcoming, DateTime now) {
  final t = i.type;
  if (t == null) return null;
  final u = now.toUtc();
  final ahead = [
    for (final e in upcoming)
      if ((e.type == t || e.type == i.alsoType) && e.end.isAfter(u) && e.details['past'] != true) e,
  ]..sort((a, b) => a.peak.compareTo(b.peak));
  return ahead.firstOrNull;
}

/// The checklist split for the Seen tab: [caught] (latest catch first) and
/// [toCatch] (those with a chance in [chances] soonest first, then the rest
/// in the checklist's own easy-first order).
({List<ChecklistItem> caught, List<ChecklistItem> toCatch}) checklistGroups(
    List<ChecklistItem> items, Map<String, DateTime> chances) {
  final caught = [for (final i in items) if (i.seen) i]
    ..sort((a, b) => (b.latest!.eventTime ?? b.latest!.at).compareTo(a.latest!.eventTime ?? a.latest!.at));
  final order = {for (final (n, i) in items.indexed) i.key: n};
  final toCatch = [for (final i in items) if (!i.seen) i]..sort((a, b) {
      final (ca, cb) = (chances[a.key], chances[b.key]);
      if (ca != null && cb != null) return ca.compareTo(cb);
      if (ca != null) return -1;
      if (cb != null) return 1;
      return order[a.key]!.compareTo(order[b.key]!);
    });
  return (caught: caught, toCatch: toCatch);
}

/// The Badges tab's groups: [sewnOn] (earned, latest first), [upNext] (up
/// to [upNextCount] not yet earned: a real chance soonest first, then the
/// furthest along), and [rest] (the other locked patches, secrets last).
/// Patches in [skip] (this season's, shown on their own) are left out.
({List<Badge> sewnOn, List<Badge> upNext, List<Badge> rest}) badgeGroups(
  List<Badge> badges,
  Iterable<SkyEvent> upcoming,
  DateTime now, {
  Set<String> skip = const {},
  int upNextCount = 3,
}) {
  final pool = [for (final b in badges) if (!skip.contains(b.id)) b];
  final sewnOn = [for (final b in pool) if (b.earned) b]..sort((a, b) => b.lastStepAt!.compareTo(a.lastStepAt!));
  final order = {for (final (n, b) in pool.indexed) b.id: n};
  final chance = {for (final b in pool) if (!b.earned) b.id: nextChance(b, upcoming, now)?.peak};
  double along(Badge b) => switch (b.progress) { final p? when p.of > 0 => p.got / p.of, _ => 0 };
  final open = [for (final b in pool) if (!b.earned && !b.hidden) b]..sort((a, b) {
      final (ca, cb) = (chance[a.id], chance[b.id]);
      if (ca != null && cb != null) return ca.compareTo(cb);
      if (ca != null) return -1;
      if (cb != null) return 1;
      final byAlong = along(b).compareTo(along(a));
      return byAlong != 0 ? byAlong : order[a.id]!.compareTo(order[b.id]!);
    });
  // Only what has a real chance or a start counts as "up next".
  final upNext = [for (final b in open) if (chance[b.id] != null || along(b) > 0) b].take(upNextCount).toList();
  final rest = [
    for (final b in pool) if (!b.earned && !b.hidden && !upNext.contains(b)) b,
    for (final b in pool) if (b.hidden) b,
  ];
  return (sewnOn: sewnOn, upNext: upNext, rest: rest);
}
