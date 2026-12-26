import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/schedule_data.dart';
import 'package:cuemap/service_people.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduleMember member(String id, String name, String permission, {bool approved = true}) =>
    ScheduleMember({
      'user_id': id, 'permission': permission, 'instruments': ['Piano', 'Vocals', 'Cello'],
      'profiles': {'display_name': name, 'status': approved ? 'approved' : 'pending'},
    });

ScheduleAssignment role(String id, String serviceId, String user, String role, String status) =>
    ScheduleAssignment({
      'id': id, 'service_id': serviceId, 'user_id': user, 'role': role, 'status': status,
    });

final service = ScheduleService({
  'id': 'service', 'name': 'Chapel service', 'service_date': '2027-01-06',
});

ScheduleData fixture({String userId = 'admin', bool owner = false}) => ScheduleData(
  teamId: 'team', teamName: 'Worship', creatorId: 'admin', userId: userId, isOwner: owner,
  members: [
    member('admin', 'Admin', 'admin'),
    member('member', 'Musician', 'viewer'),
    member('pending', 'Pending member', 'viewer', approved: false),
    member('editor', 'Editor', 'editor'),
  ],
  services: [
    service,
    ScheduleService({'id': 'other', 'name': 'Other service', 'service_date': '2027-01-07'}),
  ],
  assignments: [
    role('a', 'service', 'member', 'Piano', 'accepted'),
    role('b', 'service', 'member', 'Vocals', 'pending'),
    role('c', 'service', 'admin', 'Worship leader', 'confirmed'),
    role('d', 'other', 'member', 'Drums', 'accepted'),
  ],
  availability: [], rehearsals: [],
);

void main() {
  test('service roster groups multiple roles per member and preserves status and IDs', () {
    final groups = servicePeople(fixture(), service.id);
    expect(groups.map((g) => g.userId), ['admin', 'member']);
    final musician = groups.last;
    expect(musician.assignments.map((a) => a.id), ['a', 'b']);
    expect(musician.assignments.map((a) => a.status), ['accepted', 'pending']);
    expect(serviceRolesFor(fixture().member('member')!), contains('Cello'));
    expect(serviceRolesFor(fixture().member('member')!).where((s) => s == 'Piano'), hasLength(1));
  });

  test('batch adds every distinct role, reporting failures without losing successes', () async {
    final calls = <String>[];
    final result = await submitServiceRoles(['Drums', 'Keys', ' Drums ', 'Cello'], (name) async {
      calls.add(name);
      if (name == 'Keys') throw StateError('Already assigned');
    });
    expect(calls, ['Drums', 'Keys', 'Cello']);
    expect(result.added, ['Drums', 'Cello']);
    expect(result.failed.keys, ['Keys']);
    expect(result.complete, isFalse);

    final success = await submitServiceRoles(['Bass', 'Piano'], (_) async {});
    expect(success.complete, isTrue);
    expect(success.added, ['Bass', 'Piano']);
    await expectLater(submitServiceRoles([], (_) async {}), throwsArgumentError);
  });

  for (final width in [360.0, 1100.0]) {
    testWidgets('multi-select picker disables existing roles at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      ServiceRoleChoice? choice;
      await tester.pumpWidget(MaterialApp(
        theme: portalTheme(),
        home: Builder(builder: (ctx) => Scaffold(body: Center(child: FilledButton(
          onPressed: () async {
            choice = await showDialog<ServiceRoleChoice>(
              context: ctx,
              builder: (_) => ServiceRolePicker(
                data: fixture(), service: service, initialUserId: 'member',
              ),
            );
          },
          child: const Text('Open role picker'),
        )))),
      ));
      await tester.tap(find.text('Open role picker'));
      await tester.pumpAndSettle();

      final piano = find.byKey(const ValueKey('service-role-Piano'));
      final vocals = find.byKey(const ValueKey('service-role-Vocals'));
      expect(tester.widget<FilterChip>(piano).onSelected, isNull);
      expect(tester.widget<FilterChip>(vocals).onSelected, isNull);
      expect(find.byKey(const ValueKey('service-member-pending')), findsNothing);
      final submit = find.byKey(const ValueKey('submit-service-roles'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      for (final name in ['Drums', 'Cello']) {
        final chip = find.byKey(ValueKey('service-role-$name'));
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
      }
      expect(find.text('Invite for 2 roles'), findsOneWidget);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(choice?.userId, 'member');
      expect(choice?.roles, ['Drums', 'Cello']);
      expect(choice?.confirmNow, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  for (final userId in ['admin', 'member', 'editor']) {
    testWidgets('roster has role-specific permissions for $userId', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 950);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      String? action;
      await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Scaffold(
        body: SingleChildScrollView(child: ServicePeopleRoster(
          data: fixture(userId: userId), service: service, today: DateTime(2026, 12, 26),
          onAdd: (id) => action = 'add:$id',
          onRespond: (a, status) => action = '${a.id}:$status',
          onConfirm: (a) => action = 'confirm:${a.id}',
          onRemove: (a) => action = 'remove:${a.id}',
        )),
      )));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('roster-person-member')), findsOneWidget);
      expect(find.byKey(const ValueKey('roster-role-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('roster-role-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('roster-role-d')), findsNothing);
      expect(find.text('Piano'), findsOneWidget);
      expect(find.text('Vocals'), findsOneWidget);
      expect(find.text('Accepted'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);

      if (userId == 'admin') {
        await tester.tap(find.byKey(const ValueKey('service-add-people')));
        expect(action, 'add:null');
        await tester.tap(find.byKey(const ValueKey('roster-add-member')));
        expect(action, 'add:member');
        await tester.tap(find.byKey(const ValueKey('role-confirm-b')));
        expect(action, 'confirm:b');
        await tester.tap(find.byKey(const ValueKey('role-remove-a')));
        expect(action, 'remove:a');
      } else {
        expect(find.byKey(const ValueKey('service-add-people')), findsNothing);
        expect(find.byKey(const ValueKey('roster-add-member')), findsNothing);
        expect(find.byKey(const ValueKey('role-confirm-b')), findsNothing);
        expect(find.byKey(const ValueKey('role-remove-a')), findsNothing);
        if (userId == 'member') {
          await tester.tap(find.byKey(const ValueKey('role-accept-b')));
          expect(action, 'b:accepted');
          expect(find.byKey(const ValueKey('role-decline-c')), findsNothing);
        } else {
          expect(find.byKey(const ValueKey('role-accept-b')), findsNothing);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
