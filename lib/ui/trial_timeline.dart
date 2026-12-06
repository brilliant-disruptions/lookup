/// How the free week works, step by step: today, the reminder, the day it
/// starts. Said plainly before anyone starts a trial, so nothing about it is
/// a surprise. The reminder is real (domain/plus/trial_reminder.dart).
library;

import 'package:material_ui/material_ui.dart';

import '../domain/plus/trial_reminder.dart';
import 'theme.dart';

/// The yearly plan's free days.
const trialDays = 7;

class TrialTimeline extends StatelessWidget {
  const TrialTimeline({super.key, this.price});

  /// The yearly price as the store shows it, when it's known.
  final String? price;

  @override
  Widget build(BuildContext context) {
    const remindDay = trialDays - 2; // trialReminderBefore, in days
    assert(trialReminderBefore.inDays == trialDays - remindDay);
    final steps = [
      (
        icon: Icons.lock_open_rounded,
        when: 'Today',
        what: 'All of LookUp+ turns on. Nothing to pay today.',
        color: LookUpColors.blue,
      ),
      (
        icon: Icons.notifications_rounded,
        when: 'Day $remindDay',
        what: 'Pip reminds you the free week ends in 2 days.',
        color: LookUpColors.violet,
      ),
      (
        icon: Icons.star_rounded,
        when: 'Day $trialDays',
        what: price == null
            ? 'The yearly plan starts. Cancel before then and you pay nothing.'
            : 'The yearly plan starts at $price. Cancel before then and you pay nothing.',
        color: LookUpColors.gold,
      ),
    ];
    return Semantics(
      container: true,
      label: 'How the free week works',
      child: Column(
        key: const Key('trial-timeline'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in steps.indexed)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 30,
                  child: Column(children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: s.color.withValues(alpha: 0.18)),
                      child: Icon(s.icon, size: 16, color: s.color),
                    ),
                    // The thread between steps.
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(1),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [s.color.withValues(alpha: 0.5), steps[i + 1].color.withValues(alpha: 0.5)],
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 4, bottom: i < steps.length - 1 ? 14 : 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.when, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: LookUpColors.white)),
                      const SizedBox(height: 2),
                      Text(s.what, style: const TextStyle(fontSize: 13.5, height: 1.35, color: LookUpColors.grey)),
                    ]),
                  ),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}
