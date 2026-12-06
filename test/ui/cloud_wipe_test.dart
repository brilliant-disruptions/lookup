import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/ui/kit/cloud_wipe.dart';

Future<GlobalKey<CloudWipeState>> _mount(WidgetTester t, {bool still = false, VoidCallback? onRevealed}) async {
  final key = GlobalKey<CloudWipeState>();
  await t.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      // In a scroll view, as on the caught-it screen: rubbing must not scroll it.
      child: Scaffold(
        body: ListView(children: [
          Center(child: CloudWipe(key: key, size: 200, onRevealed: onRevealed, child: const Text('patch'))),
          const SizedBox(height: 2000),
        ]),
      ),
    ),
  ));
  return key;
}

void main() {
  testWidgets('a short rub clears a little and keeps it covered', (t) async {
    final key = await _mount(t);
    final c = t.getCenter(find.byType(CloudWipe));
    final g = await t.startGesture(c - const Offset(30, 0));
    await g.moveBy(const Offset(30, 0));
    await g.up();
    await t.pump();
    expect(key.currentState!.cleared, greaterThan(0));
    expect(key.currentState!.revealed, isFalse);
  });

  testWidgets('rubbing most of it away parts the rest, and the page never scrolls', (t) async {
    var told = 0;
    final key = await _mount(t, onRevealed: () => told++);
    final box = t.getRect(find.byType(CloudWipe));
    final g = await t.startGesture(box.topLeft + const Offset(20, 20));
    for (var y = 20.0; y <= 180; y += 25) {
      await g.moveTo(box.topLeft + Offset(20, y));
      await g.moveTo(box.topLeft + Offset(180, y));
    }
    await g.up();
    await t.pump();
    expect(key.currentState!.revealed, isTrue);
    expect(told, 1);
    expect(t.getRect(find.byType(CloudWipe)), box, reason: 'the rub belongs to the clouds, not the scroll');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('patch'), findsOneWidget);
  });

  testWidgets('a tap reveals it straight away', (t) async {
    final key = await _mount(t);
    await t.tap(find.byType(CloudWipe));
    await t.pump();
    expect(key.currentState!.revealed, isTrue);
  });

  testWidgets('Reduce Motion: a tap reveals it', (t) async {
    final key = await _mount(t, still: true);
    await t.tap(find.byType(CloudWipe));
    await t.pump(const Duration(seconds: 1));
    expect(key.currentState!.revealed, isTrue);
    expect(find.text('patch'), findsOneWidget);
  });

  testWidgets('a screen reader can open it', (t) async {
    final semantics = t.ensureSemantics();
    final key = await _mount(t);
    expect(find.bySemanticsLabel('Clear the clouds'), findsOneWidget);
    t.semantics.tap(find.semantics.byLabel('Clear the clouds'));
    await t.pump();
    expect(key.currentState!.revealed, isTrue);
    semantics.dispose();
  });
}
