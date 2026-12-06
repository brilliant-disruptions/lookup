import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/plan/tonight_strip.dart';
import 'package:lookup/ui/theme.dart';
import 'package:lookup/ui/widgets/tonight_strip.dart';

void main() {
  testWidgets('Home\'s tonight bar is words at the ends, never times or degrees', (t) async {
    final now = DateTime.utc(2026, 10, 21, 4);
    final strip = tonightStrip(now: now, lat: 36.17, lon: -86.78, events: const [])!;
    await t.pumpWidget(MaterialApp(
      theme: buildLookUpTheme(),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: TonightStripBar(strip: strip, now: now))),
    ));
    expect(find.text('Dusk'), findsOneWidget);
    expect(find.text('Dawn'), findsOneWidget);
    expect(find.text('Now'), findsOneWidget);
    final words = find.byType(Text).evaluate().map((e) => (e.widget as Text).data ?? '').join(' ');
    expect(words, isNot(contains('°')));
    expect(RegExp(r'\d').hasMatch(words), isFalse, reason: 'the headline gives the time');
    expect(find.bySemanticsLabel(RegExp('dusk to dawn')), findsOneWidget);
  });
}
