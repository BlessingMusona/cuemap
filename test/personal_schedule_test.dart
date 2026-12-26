import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/personal_schedule.dart';
import 'package:cuemap/schedule_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduleData fixture() => ScheduleData(
  teamId: 'team', teamName: 'Test team', creatorId: 'admin',
  userId: 'me', isOwner: false, members: [], availability: [], rehearsals: [],
  services: [
    ScheduleService({'id': 'pending', 'name': 'Morning service', 'service_date': '2027-01-06'}),
    ScheduleService({'id': 'accepted', 'name': 'Evening service', 'service_date': '2027-01-11'}),
    ScheduleService({'id': 'other', 'name': 'Other member service', 'service_date': '2027-01-12'}),
    ScheduleService({'id': 'past', 'name': 'Past service', 'service_date': '2026-12-15'}),
    ScheduleService({'id': 'confirmed', 'name': 'Chapel service', 'service_date': '2027-01-25'}),
  ],
  assignments: [
    ScheduleAssignment({'id': 'a', 'service_id': 'pending', 'user_id': 'me', 'role': 'Keys', 'status': 'pending'}),
    ScheduleAssignment({'id': 'b', 'service_id': 'accepted', 'user_id': 'me', 'role': 'Bass', 'status': 'accepted'}),
    ScheduleAssignment({'id': 'c', 'service_id': 'other', 'user_id': 'someone', 'role': 'Drums', 'status': 'accepted'}),
    ScheduleAssignment({'id': 'd', 'service_id': 'past', 'user_id': 'me', 'role': 'Vocals', 'status': 'accepted'}),
    ScheduleAssignment({'id': 'e', 'service_id': 'confirmed', 'user_id': 'me', 'role': 'Piano', 'status': 'confirmed'}),
  ],
);

void main() {
  testWidgets('My schedule shows only my future assignments and real response actions', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    String? opened, response;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Scaffold(
      body: WorkspacePage(children: [
        PersonalSchedule(data: fixture(), now: DateTime(2027,1,1),
          onOpenService: (id) => opened = id,
          onResponse: (a, value) => response = '${a.id}:$value'),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Morning service'), findsOneWidget);
    expect(find.text('Evening service'), findsOneWidget);
    expect(find.text('Confirmed by admin'), findsOneWidget);
    expect(find.text('Other member service'), findsNothing);
    expect(find.text('Past service'), findsNothing);
    await tester.tap(find.text('Accept'));
    expect(response, 'a:accepted');
    await tester.tap(find.text('Evening service'));
    expect(opened, 'accepted');
    await tester.tap(find.byKey(const ValueKey('schedule-day-2027-1-6')));
    await tester.pumpAndSettle();
    expect(find.text('Evening service'), findsNothing);
    expect(find.text('Morning service'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('Evening service'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone schedule prioritizes invitations and expands calendar on demand', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Scaffold(
      body: WorkspacePage(children: [
        PersonalSchedule(data: fixture(), now: DateTime(2027,1,1),
          onOpenService: (_) {}, onResponse: (_, _) {}),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Morning service'), findsOneWidget);
    final day = find.byKey(const ValueKey('schedule-day-2027-1-6'));
    expect(day, findsNothing);
    await tester.tap(find.byKey(const ValueKey('personal-calendar-toggle')));
    await tester.pumpAndSettle();
    expect(day, findsOneWidget);
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(find.text('Evening service'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
