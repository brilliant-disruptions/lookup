/// "Your sky, ready": the end of setting up, after the alert ask and
/// before the one-time offer.
///
/// First Pip shows its work (the labor illusion: people value what they see
/// being made for them): one at a time, the things it's checking drift in
/// as glass bubbles around Pip (the passes over their place, how dark their
/// sky is, what they picked), a line says what it's doing, and the bubbles
/// sink into Pip, which squishes as each lands. Then the sky's own summary
/// builds in row by row, every line from their answers and their sky
/// (domain/onboarding/sky_ready.dart), under a glow rising from the horizon.
///
/// About three seconds. A tap skips to the summary; Reduce Motion starts there.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/onboarding/sky_ready.dart';
import '../../domain/sky/visibility.dart';
import '../format.dart';
import '../kit/kit.dart';
import '../theme.dart';

/// How long Pip shows its work before the summary.
const skyReadyWork = Duration(milliseconds: 3200);

class SkyReadyPage extends StatefulWidget {
  const SkyReadyPage({super.key, required this.ready, required this.place, required this.onNext});
  final SkyReady ready;

  /// Their place's name, when known.
  final String? place;
  final VoidCallback onNext;

  @override
  State<SkyReadyPage> createState() => _SkyReadyPageState();
}

typedef _Bubble = ({IconData icon, Color color, String doing});

class _SkyReadyPageState extends State<SkyReadyPage> with SingleTickerProviderStateMixin {
  late final AnimationController _work = AnimationController(vsync: this, duration: skyReadyWork);
  bool _done = false;
  int _landed = 0;

  late final List<_Bubble> _bubbles = [
    (
      icon: Icons.satellite_alt_rounded,
      color: LookUpColors.blue,
      doing: widget.place == null ? 'Finding passes over you' : 'Finding passes over ${widget.place}',
    ),
    (icon: Icons.light_mode_rounded, color: LookUpColors.gold, doing: 'Checking how dark your sky is'),
    (icon: Icons.auto_awesome_rounded, color: LookUpColors.violet, doing: 'Lining up what you picked'),
  ];

  /// Where in the work each bubble arrives (0–1); all sink into Pip at [_sink].
  static const _arrive = [0.04, 0.24, 0.44];
  static const _sink = 0.68;

  @override
  void initState() {
    super.initState();
    _work.addListener(_tick);
    _work.addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done || _work.isAnimating) return;
    MediaQuery.disableAnimationsOf(context) ? _done = true : _work.forward();
  }

  void _tick() {
    // Pip squishes as each bubble sinks in.
    final landed = _work.value < _sink ? 0 : ((_work.value - _sink) / 0.07).floor().clamp(0, _bubbles.length);
    if (landed != _landed) setState(() => _landed = landed);
  }

  void _finish() {
    if (_done || !mounted) return;
    _work.stop();
    setState(() => _done = true);
  }

  @override
  void dispose() {
    _work.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SkyBackdrop(
          child: Stack(fit: StackFit.expand, children: [
            // A glow rising from the horizon as the summary arrives.
            Positioned.fill(child: IgnorePointer(child: _Dawn(up: _done))),
            SafeArea(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                switchInCurve: Curves.easeOut,
                child: _done ? _summary() : _working(),
              ),
            ),
          ]),
        ),
      );

  Widget _working() => GestureDetector(
        key: const Key('sky-ready-working'),
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: Column(children: [
          const Spacer(flex: 3),
          SizedBox(
            width: 300,
            height: 300,
            child: AnimatedBuilder(
              animation: _work,
              builder: (context, _) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                for (final (i, b) in _bubbles.indexed) _bubble(i, b, _work.value),
                Transform.scale(
                  scale: 1 + 0.12 * _glow(_work.value),
                  child: PipMark(size: 96, mood: PipMood.focused, poke: _landed),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 28),
          AnimatedBuilder(
            animation: _work,
            builder: (context, _) {
              final at = _arrive.lastIndexWhere((a) => _work.value >= a).clamp(0, _bubbles.length - 1);
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Text(
                  '${_bubbles[at].doing}…',
                  key: ValueKey(at),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: LookUpColors.white),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          const Text('Pip is getting your sky ready', style: TextStyle(fontSize: 13, color: LookUpColors.grey)),
          const Spacer(flex: 4),
        ]),
      );

  /// Pip brightens as the bubbles sink in.
  static double _glow(double t) => t < _sink ? 0 : math.sin(((t - _sink) / (1 - _sink)).clamp(0, 1) * math.pi);

  /// One bubble: drifts in from off to one side, bobs in orbit round Pip,
  /// then sinks into it.
  Widget _bubble(int i, _Bubble b, double t) {
    final start = _arrive[i];
    if (t < start) return const SizedBox.shrink();
    final angle = -math.pi / 2 + i * (2 * math.pi / _bubbles.length) + 0.35;
    final orbit = Offset(math.cos(angle), math.sin(angle)) * 104;
    final from = Offset(math.cos(angle), math.sin(angle)) * 230 + Offset(i.isEven ? -60 : 60, 40);
    final inT = Curves.easeOutCubic.transform(((t - start) / 0.2).clamp(0.0, 1.0));
    final sinkStart = _sink + i * 0.07;
    final sinkT = Curves.easeInCubic.transform(((t - sinkStart) / 0.12).clamp(0.0, 1.0));
    final bob = Offset(0, math.sin((t * 6 + i) * math.pi) * 4) * (1 - sinkT);
    final at = Offset.lerp(Offset.lerp(from, orbit, inT), Offset.zero, sinkT)! + bob;
    final scale = (0.6 + 0.4 * inT) * (1 - 0.8 * sinkT);
    final opacity = inT * (1 - sinkT);
    return Transform.translate(
      offset: at,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: scale,
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.35, -0.4),
                colors: [Colors.white.withValues(alpha: 0.28), b.color.withValues(alpha: 0.16)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
              boxShadow: [BoxShadow(color: b.color.withValues(alpha: 0.35), blurRadius: 18)],
            ),
            child: Icon(b.icon, color: b.color, size: 26),
          ),
        ),
      ),
    );
  }

  Widget _summary() {
    final r = widget.ready;
    final rows = <({String key, IconData icon, Color color, String text})>[
      if (r.wantsStation)
        (
          key: 'passes',
          icon: Icons.satellite_alt_rounded,
          color: LookUpColors.blue,
          text: switch (r.passesThisWeek) {
            0 => 'No space station passes this week. Pip\'s watching for the next.',
            1 => 'One space station pass over you this week',
            final n => '$n space station passes over you this week',
          },
        ),
      if (r.darkness case final d?)
        (
          key: 'dark',
          icon: Icons.light_mode_rounded,
          color: LookUpColors.gold,
          text: switch (d) {
            SkyDarkness.city => 'City lights here: Pip will pick the brightest sights',
            SkyDarkness.suburbs => 'A suburban glow here: the main constellations show',
            SkyDarkness.dark => 'A dark sky here: the Milky Way shows',
          },
        ),
      (
        key: 'kinds',
        icon: Icons.auto_awesome_rounded,
        color: LookUpColors.violet,
        text: switch (r.kinds) {
          0 => 'Nothing picked yet: Pip stays quiet until you choose in Settings',
          1 => 'Pip is watching for the one kind of sight you picked',
          final n => 'Pip is watching for $n kinds of sight',
        },
      ),
      if (r.next case final e?)
        (
          key: 'coming',
          icon: Icons.notifications_active_rounded,
          color: LookUpColors.good,
          text: 'Next up: ${eventTitle(e)} · ${fmtDay(e.start)}, ${fmtTime(e.start)}',
        ),
    ];
    final still = MediaQuery.disableAnimationsOf(context);
    Widget rise(int i, Widget child) => still ? child : Rise(delay: Duration(milliseconds: 140 + 160 * i), child: child);
    return Column(
      key: const Key('sky-ready'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Center(child: PipMark(size: 72, mood: PipMood.happy)),
              const SizedBox(height: 10),
              const Kicker('Built from what you told Pip', color: LookUpColors.good),
              const SizedBox(height: 8),
              Text(
                widget.place == null ? 'Your sky is ready.' : 'Your sky over ${widget.place} is ready.',
                style: display(28, weight: FontWeight.w700, height: 1.1),
              ),
              const SizedBox(height: 18),
              for (final (i, row) in rows.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: rise(
                    i,
                    GlassCard(
                      key: Key('sky-ready-${row.key}'),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Row(children: [
                        EventGlyph(icon: row.icon, color: row.color, size: 34),
                        const SizedBox(width: 12),
                        Expanded(child: Text(row.text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.3))),
                        Icon(Icons.check_circle_rounded, size: 18, color: row.color.withValues(alpha: 0.9)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(key: const Key('sky-ready-next'), onPressed: widget.onNext, child: const Text('Next')),
          ),
        ),
      ],
    );
  }
}

/// A soft glow that rises from the bottom edge, like the sky brightening
/// over the horizon. Still under Reduce Motion (it's simply there).
class _Dawn extends StatelessWidget {
  const _Dawn({required this.up});
  final bool up;
  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: up ? 1 : 0.25),
      duration: still ? Duration.zero : const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Align(
        alignment: Alignment.bottomCenter,
        child: FractionalTranslation(
          translation: Offset(0, 0.55 - 0.2 * v),
          child: FractionallySizedBox(
            widthFactor: 1.6,
            child: AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    LookUpColors.blue.withValues(alpha: 0.30 * v),
                    LookUpColors.violet.withValues(alpha: 0.12 * v),
                    Colors.transparent,
                  ], stops: const [0, 0.45, 0.72]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
