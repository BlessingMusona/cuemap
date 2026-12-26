import 'package:cuemap/last_team_portal.dart';
import 'package:cuemap/team_portal_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

TeamPortalOption team(String id, {String? name, String role = 'viewer'}) =>
    TeamPortalOption({'id': id, 'name': name ?? id}, role);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('first visit does not guess a team or request a directory twice', () async {
    var calls = 0;
    final result = await restoreLastTeamPortal(
      userId: 'alice',
      load: () async {
        calls++;
        return [team('chapel')];
      },
    );
    expect(result, isNull);
    expect(calls, 0);
  });

  test('restores the chosen team using its fresh name and permissions', () async {
    await rememberLastTeamPortal(userId: 'alice', teamId: 'chapel');
    final updated = team('chapel', name: 'Chapel 2027', role: 'editor');
    final result = await restoreLastTeamPortal(
      userId: 'alice',
      load: () async => [team('sunday'), updated],
    );
    expect(result, same(updated));
    expect(result?.name, 'Chapel 2027');
    expect(result?.permission, 'editor');
  });

  test('switching teams replaces the saved portal for that account only', () async {
    await rememberLastTeamPortal(userId: 'alice', teamId: 'chapel');
    await rememberLastTeamPortal(userId: 'bob', teamId: 'sunday');
    await rememberLastTeamPortal(userId: 'alice', teamId: 'new');
    Future<List<TeamPortalOption>> load() async =>
        [team('chapel'), team('sunday'), team('new')];
    expect((await restoreLastTeamPortal(userId: 'alice', load: load))?.id, 'new');
    expect((await restoreLastTeamPortal(userId: 'bob', load: load))?.id, 'sunday');
    expect(await restoreLastTeamPortal(userId: 'charlie', load: load), isNull);
  });

  test('revoked or deleted teams are never restored', () async {
    await rememberLastTeamPortal(userId: 'alice', teamId: 'chapel');
    expect(await restoreLastTeamPortal(
      userId: 'alice', load: () async => [team('sunday')],
    ), isNull);
    expect(await restoreLastTeamPortal(
      userId: 'alice', load: () async => [],
    ), isNull);
  });

  test('temporary directory failures preserve the last choice for next launch', () async {
    await rememberLastTeamPortal(userId: 'alice', teamId: 'chapel');
    expect(await restoreLastTeamPortal(
      userId: 'alice', load: () async => throw StateError('Offline'),
    ), isNull);
    expect((await restoreLastTeamPortal(
      userId: 'alice', load: () async => [team('chapel')],
    ))?.id, 'chapel');
  });
}
