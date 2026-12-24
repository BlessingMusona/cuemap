import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/service_plan.dart';

Map<String, dynamic> service(String name, String day, [List<String> songs = const []]) =>
    {'name': name, 'service_date': day, 'song_ids': songs};

void main() {
  test('service dates stay on the given calendar day', () {
    expect(parseServiceDate('2026-12-20'), DateTime(2026, 12, 20));
    expect(parseServiceDate('2026-12-20T23:00:00-05:00'), DateTime(2026, 12, 20));
    expect(parseServiceDate('2026-02-30'), isNull);
    expect(parseServiceDate('not a date'), isNull);
    expect(parseServiceDate('2024-02-29'), DateTime(2024, 2, 29));
    expect(serviceDateKey(DateTime(2026, 1, 2, 18)), '2026-01-02');
  });

  test('calendar crosses months and years without skipping dates', () {
    final cells = calendarCells(DateTime(2027, 1, 20));
    expect(cells.length, 42);
    expect(cells.first, DateTime(2026, 12, 27));
    expect(cells.last, DateTime(2027, 2, 6));
    expect(cells.first.weekday, DateTime.sunday);
    expect(cells[5], DateTime(2027, 1, 1));
    expect(monthStart(DateTime(2026, 12), 1), DateTime(2027, 1));
    expect(addCalendarDays(DateTime(2026, 3, 7), 7), DateTime(2026, 3, 14));
  });

  test('upcoming includes today; past is newest first; invalid dates stay in All', () {
    final rows = [
      service('Sunday next', '2026-12-27'),
      service('Friday', '2026-12-18'),
      service('Sunday today', '2026-12-20'),
      service('Thursday', '2026-12-17'),
      service('Old import', 'unknown'),
    ];
    final today = DateTime(2026, 12, 20, 14);
    List<String> names(ServiceScope scope, [String query = '']) =>
        filterServices(rows, query: query, scope: scope, today: today)
            .map((r) => r['name'] as String).toList();
    expect(names(ServiceScope.upcoming), ['Sunday today', 'Sunday next']);
    expect(names(ServiceScope.past), ['Friday', 'Thursday']);
    expect(names(ServiceScope.upcoming, 'nexT'), ['Sunday next']);
    expect(names(ServiceScope.all).last, 'Old import');
  });

  test('copy preserves order and repeated songs but not source identity', () {
    final original = ServicePlan.fromRow({
      ...service('Sunday', '2026-12-27', ['a', 'b', 'a']),
      'id': 'existing',
      'revision': 4,
      'team_id': 'team',
    }, fallbackDate: DateTime(2026));
    final copy = original.duplicate();
    expect(copy.name, 'Sunday (copy)');
    expect(copy.date, DateTime(2027, 1, 3));
    expect(copy.songIds, ['a', 'b', 'a']);
    expect(copy.toValues().keys, unorderedEquals(['name', 'service_date', 'song_ids']));
    expect(copy.toValues()['id'], isNull);
    expect(original.sameAs(copy), isFalse);
    expect(original.sameAs(ServicePlan.fromRow(original.toValues(), fallbackDate: DateTime(2020))), isTrue);
  });

  test('duplicate song entries have unique stable tokens and reorder correctly', () {
    final queue = ServiceQueue(['a', 'b', 'a']);
    final first = queue.entries.first.token;
    final last = queue.entries.last.token;
    expect(first, isNot(last));
    queue.reorder(2, 0);
    expect(queue.ids, ['a', 'a', 'b']);
    expect(queue.entries.first.token, last);
    queue.remove(first);
    expect(queue.ids, ['a', 'b']);
    expect(queue.entries.first.token, last);
    queue.append(['b']);
    expect(queue.ids, ['a', 'b', 'b']);
    expect(queue.entries.map((entry) => entry.token).toSet().length, 3);
    queue.reorder(0, 3);
    expect(queue.ids, ['b', 'b', 'a']);
  });

  test('song search matches title, artist, key and tempo', () {
    final song = {'title': 'Sunday song', 'artist': 'Team', 'key': 'D', 'tempo': '120'};
    expect(matchesSong(song, 'SUNDAY'), isTrue);
    expect(matchesSong(song, 'key d'), isTrue);
    expect(matchesSong(song, '120'), isTrue);
    expect(matchesSong(song, 'team'), isTrue);
    expect(matchesSong(song, '99'), isFalse);
  });

  test('service plan snapshots are independent of mutable draft lists', () {
    final ids = ['a', 'b'];
    final plan = ServicePlan(name: ' Sunday ', date: DateTime(2026, 12, 20, 10), songIds: ids);
    ids.add('c');
    expect(plan.songIds, ['a', 'b']);
    expect(plan.name, 'Sunday');
    expect(plan.date, DateTime(2026, 12, 20));
    final changed = ServicePlan(name: 'Sunday', date: plan.date, songIds: ['b', 'a']);
    expect(plan.sameAs(changed), isFalse);
  });
}
