/// Taking a catch out of the Log, when the person asks to: what it costs in
/// patches, in words, so the confirm can say so before it goes. Pure.
library;

import 'sighting.dart';
import 'sky_log.dart';

/// What the patches lose if the catch [eventId] leaves [all]: a patch that
/// comes off ("Straight up comes off") or a level that drops ("Station
/// spotter goes back to bronze"). Empty when nothing changes.
List<String> removalCosts(List<Sighting> all, String eventId, {DateTime? onboardedAt}) {
  final before = SkyLog.from(all, onboardedAt: onboardedAt).badges;
  final after = {
    for (final b in SkyLog.from([for (final s in all) if (s.eventId != eventId) s], onboardedAt: onboardedAt).badges) b.id: b,
  };
  return [
    for (final b in before)
      if (after[b.id] case final a? when b.earned)
        if (!a.earned)
          '${b.title} comes off'
        else if (a.tier != null && a.tier != b.tier)
          '${b.title} goes back to ${a.tier!.label.toLowerCase()}',
  ];
}
