import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/sky/tonight.dart';
import 'package:lookup/domain/sky/visibility.dart';
import 'package:lookup/state/plan_state.dart';
import 'package:lookup/ui/favourites_screen.dart';

void main() {
  test('a favourite says when and where in words, never degrees', () {
    final best = DateTime(2026, 11, 20, 21, 40);
    final FavouriteOutlook f = (
      id: 'planet:saturn',
      night: 0,
      sighting: SkySighting(best: best, altDeg: 40, azDeg: 135, verdict: Seeability.values.first),
    );
    final words = favouriteWhen(f, null);
    expect(words, startsWith('Tonight · best'));
    expect(words, endsWith('southeast'));
    expect(words, isNot(contains('°')));
    expect(favouriteWhen((id: 'con:Ori', night: null, sighting: null), null),
        'Not well placed in the next two weeks');
  });
}
