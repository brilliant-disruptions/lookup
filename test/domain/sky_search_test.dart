import 'package:flutter_test/flutter_test.dart';
import 'package:lookup/domain/sky/sky_search.dart';

typedef T = ({String id, String name});

void main() {
  const items = <T>[
    (id: 'moon', name: 'The Moon'),
    (id: 'planet:saturn', name: 'Saturn'),
    (id: 'planet:mars', name: 'Mars'),
    (id: 'Ori', name: 'Orion'),
    (id: 'UMa', name: 'Ursa Major'),
    (id: 'Sgr', name: 'Sagittarius'),
    (id: 'm42', name: 'Orion Nebula'),
    (id: 'm45', name: 'The Pleiades'),
    (id: 'star:Betelgeuse', name: 'Betelgeuse'),
  ];
  List<SkySearchHit<T>> find(String q) =>
      searchSky(q, items, name: (x) => x.name, aliases: (x) => skySearchAliases[x.id] ?? const []);
  List<String> names(String q) => [for (final h in find(q)) h.item.name];

  test('the start of a name finds it, whatever the case', () {
    expect(names('sat'), ['Saturn']);
    expect(names('BETEL'), ['Betelgeuse']);
  });

  test('a whole name first, then names that start with it, then a word inside', () {
    expect(names('orion'), ['Orion', 'Orion Nebula']);
    expect(names('major'), ['Ursa Major']);
    expect(names('or'), ['Orion', 'Orion Nebula', 'Ursa Major'], reason: 'starts with it, then inside (Ursa Major)');
    expect(names('a'), ['Saturn', 'Mars', 'Ursa Major', 'Sagittarius', 'Orion Nebula', 'The Pleiades'],
        reason: 'all inside: ties keep the list order');
  });

  test('"the" is ignored, and the bold falls on the words typed', () {
    final moon = find('the moon').single;
    expect(moon.item.name, 'The Moon');
    final pleiades = find('plei').single;
    expect(pleiades.item.name.substring(pleiades.start, pleiades.end), 'Plei');
    final nebula = find('neb').single;
    expect(nebula.item.name.substring(nebula.start, nebula.end), 'Neb');
  });

  test('everyday names find the chart name, and say so', () {
    final dipper = find('big dipper').single;
    expect(dipper.item.name, 'Ursa Major');
    expect(dipper.via, 'Big Dipper');
    expect(dipper.start, -1);
    expect(names('seven sisters'), ['The Pleiades']);
    expect(names('m42'), ['Orion Nebula']);
    expect(names('teapot'), ['Sagittarius']);
  });

  test('a chart-name match beats an everyday one', () {
    // "hunter" is Orion's everyday name; nothing is called Hunter.
    expect(names('hunter'), ['Orion']);
    // "M" starts the Moon, Mars and M42's everyday name: the names first.
    expect(names('m').take(3), ['The Moon', 'Mars', 'Orion Nebula']);
  });

  test('nothing typed, or nothing like it: no results', () {
    expect(find(''), isEmpty);
    expect(find('   '), isEmpty);
    expect(find('zzz'), isEmpty);
  });
}
