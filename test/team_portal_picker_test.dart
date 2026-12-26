import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/team_portal_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const myId = 'member';
final rows = <Map<String, dynamic>>[
  {'id': 'a', 'name': 'Chapel', 'creator': myId},
  {'id': 'b', 'name': 'Sunday team', 'creator': 'other'},
  {'id': 'c', 'name': 'Unrelated team', 'creator': 'other'},
];
final memberships = <Map<String, dynamic>>[
  {'team_id': 'a', 'user_id': myId, 'permission': 'admin'},
  {'team_id': 'b', 'user_id': myId, 'permission': 'viewer'},
  {'team_id': 'c', 'user_id': 'other', 'permission': 'admin'},
];

List<TeamPortalOption> directory({bool owner = false}) => authorizedTeamPortals(
  teams: rows, memberships: memberships, userId: myId, owner: owner);

void main() {
  test('ordinary members only see their own server-visible teams', () {
    final list = directory();
    expect(list.map((t) => t.id), ['a', 'b']);
    expect(list.first.role, 'Administrator');
    expect(list.last.role, 'Viewer');
    expect(directory(owner: true).map((t) => t.id), ['a', 'b', 'c']);
    // Membership records alone cannot expose a team that RLS did not return.
    expect(authorizedTeamPortals(teams: [rows.first], memberships: memberships,
      userId: myId, owner: false).map((t) => t.id), ['a']);
  });

  test('creating a team requires fresh authorized membership and a new ID', () {
    final before = directory();
    final created = TeamPortalOption({'id': 'new', 'name': 'New team', 'creator': myId}, 'admin');
    expect(createdTeamPortal(before: before, after: [...before, created],
      result: null, name: created.name, userId: myId)?.id, 'new');
    expect(createdTeamPortal(before: before, after: before,
      result: 'a', name: 'Chapel', userId: myId), isNull);
    expect(createdTeamPortal(before: before, after: [...before, created,
      TeamPortalOption({'id': 'new2', 'name': 'New team', 'creator': myId}, 'admin')],
      result: null, name: created.name, userId: myId), isNull);
  });

  testWidgets('member chooses a team after sign-in; revoked access prevents entry', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var visible = directory();
    String? selected;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: TeamPortalPicker(
      name: 'Member', userId: myId, load: () async => visible,
      createTeam: (_) async => null, onSelect: (team) => selected = team.id,
      onSignOut: () {}, onPersonal: () {},
    )));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Unrelated team'), findsNothing);
    // Access to the Sunday team is removed after initial directory load.
    visible = [visible.first];
    await tester.tap(find.byKey(const ValueKey('team-portal-b')));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('You no longer have access to that team.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('team-portal-a')));
    await tester.pumpAndSettle();
    expect(selected, 'a');
    expect(tester.takeException(), isNull);
  });

  testWidgets('new team portal is entered by its newly authorized ID', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 850);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var visible = <TeamPortalOption>[];
    String? selected;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: TeamPortalPicker(
      name: 'Member', userId: myId, load: () async => visible,
      createTeam: (name) async {
        visible = [TeamPortalOption({'id': 'new', 'name': name, 'creator': myId}, 'admin')];
        return 'new';
      },
      onSelect: (team) => selected = team.id,
      onSignOut: () {}, onPersonal: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('You are not in a team yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('create-team-portal')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'New choir');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Create portal')).onPressed, isNotNull);
    await tester.tap(find.text('Create portal'));
    await tester.pumpAndSettle();
    expect(selected, 'new');
    expect(tester.takeException(), isNull);
  });

  testWidgets('active identity remains on nested routes on both desktop and phone', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1320, 850);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var switched = 0;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(),
      builder: (_, child) => WorkspaceShell(
        header: ActiveTeamHeader(team: directory().first, onSwitch: () => switched++),
        sidebar: (_) => const SizedBox(width: 188), child: child!,
      ),
      home: Builder(builder: (context) => Scaffold(body: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Nested route')))),
        child: const Text('Open'),
      ))),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Nested route'), findsOneWidget);
    expect(find.byKey(const ValueKey('active-team-name')), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('Chapel'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('switch-team-portal')));
    expect(switched, 1);
    expect(tester.takeException(), isNull);
  });
}
