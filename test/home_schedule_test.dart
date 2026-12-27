import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/home_schedule.dart';
import 'package:cuemap/schedule_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 12, 26, 15);
final services = [
  HomeService(id: 'second', name: '25 Jan Chapel', date: DateTime(2027, 1, 25)),
  HomeService(id: 'first', name: 'Jterm Chapel', date: DateTime(2027, 1, 6)),
  HomeService(id: 'past', name: 'Past service', date: DateTime(2026, 12, 25)),
  const HomeService(id: 'undated', name: 'Undated service', date: null),
  HomeService(id: 'unassigned', name: 'Other service', date: DateTime(2027, 2, 2)),
  HomeService(id: 'february', name: 'February Gathering', date: DateTime(2027, 2, 10)),
];

ScheduleAssignment assignment(String id, String service, String user, String role, String status) =>
    ScheduleAssignment({'id': id, 'service_id': service, 'user_id': user, 'role': role, 'status': status});

final assignments = [
  assignment('a', 'first', 'me', 'Drums', 'confirmed'),
  assignment('b', 'second', 'me', 'Keys', 'pending'),
  assignment('c', 'unassigned', 'other', 'Vocals', 'accepted'),
  assignment('d', 'past', 'me', 'Piano', 'accepted'),
  assignment('e', 'not-in-team', 'me', 'Bass', 'accepted'),
  assignment('f', 'undated', 'me', 'Guitar', 'accepted'),
  assignment('g', 'february', 'me', 'Piano', 'accepted'),
];

void main() {
  test('only dated upcoming services from the active feed, in date order', () {
    expect(upcomingHomeServices(services, today).map((s) => s.id),
      ['first', 'second', 'unassigned', 'february']);
    expect(upcomingHomeServices([
      HomeService(id: 'today', name: 'Today', date: DateTime(2026, 12, 26)),
    ], today).single.id, 'today');
  });

  test('assignments exclude other people, services outside this team and history', () {
    expect(upcomingHomeAssignments(services: services, assignments: assignments,
      userId: 'me', now: today).map((r) => r.assignment.id), ['a', 'b', 'g']);
  });

  test('personal assignments are grouped by month in chronological order', () {
    final grouped = groupHomeAssignments(upcomingHomeAssignments(
      services: services, assignments: assignments, userId: 'me', now: today,
    ));
    expect(grouped.keys, [DateTime(2027, 1), DateTime(2027, 2)]);
    expect(grouped[DateTime(2027, 1)]!.map((r) => r.assignment.id), ['a', 'b']);
    expect(grouped[DateTime(2027, 2)]!.single.assignment.id, 'g');
  });

  for (final width in [320.0, 390.0, 600.0, 900.0, 1400.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('minimal schedule works at $width in ${brightness.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 850);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        String? action;

        await tester.pumpWidget(MaterialApp(
          theme: portalTheme(brightness),
          home: Scaffold(
            appBar: WorkspaceTopBar(
              title: 'Home', sectionIcon: Icons.home_outlined, appName: 'CueMap Pro',
              desktop: width >= 760, accountName: 'Blessing Musona', isOwner: true,
              mode: ThemeMode.system, activeTeamName: 'Chapel 2026-27',
              onSwitchTeam: () => action = 'switch',
              onAppearanceChanged: (_) {}, onAccountSettings: () {},
              onSignOut: () {}, onShare: () {},
            ),
            body: HomeSchedule(
              now: today, userId: 'me', services: services, assignments: assignments,
              onOpenAssignment: (id) => action = 'assignment:$id',
              onCalendar: () => action = 'calendar',
              onMySchedule: () => action = 'schedule',
              onRetry: () => action = 'retry',
            ),
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.text('My assignments'), findsOneWidget);
        if (width < 600) {
          expect(find.text('My schedule'), findsOneWidget);
          expect(find.text('Saturday, December 26, 2026'), findsOneWidget);
          expect(find.text('Manage schedule'), findsNothing);
        }
        expect(find.text('All services'), findsNothing);
        expect(find.byType(TabBar), findsNothing);
        expect(find.text('Jterm Chapel'), findsOneWidget);
        expect(find.text('Past service'), findsNothing);
        expect(find.text('Undated service'), findsNothing);
        expect(find.text('Other service'), findsNothing);
        expect(find.text('Vocals'), findsNothing);
        expect(find.text('New service'), findsNothing);
        expect(find.text('Quick actions'), findsNothing);
        expect(find.text('Service calendar'), findsNothing);
        expect(find.byType(Card), findsNothing);
        expect(find.byKey(const ValueKey('home-month-2027-1')), findsOneWidget);
        expect(find.text('Drums'), findsOneWidget);
        expect(find.text('Confirmed'), findsOneWidget);
        expect(find.text('Keys'), findsOneWidget);
        expect(find.text('Awaiting response'), findsOneWidget);
        expect(find.text('Role'), width >= 760 ? findsWidgets : findsNothing);
        expect(find.byKey(const ValueKey('active-team-name')), findsOneWidget);
        expect(find.byTooltip('Appearance'), findsNothing);
        expect(find.text('Share app'), findsNothing);

        await tester.tap(find.byKey(const ValueKey('switch-team-portal')));
        expect(action, 'switch');
        await tester.tap(find.byKey(const ValueKey('home-calendar')));
        expect(action, 'calendar');
        await tester.tap(find.byKey(const ValueKey('home-manage-schedule')));
        expect(action, 'schedule');
        await tester.tap(find.byKey(const ValueKey('home-assignment-b')));
        expect(action, 'assignment:second');
        final february = find.byKey(const ValueKey('home-month-2027-2'));
        await tester.scrollUntilVisible(february, 150);
        expect(february, findsOneWidget);
        expect(find.text('February Gathering'), findsOneWidget);
        expect(find.text('Accepted'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('viewer and empty states, assignment failure is not an empty success', (tester) async {
    var retries = 0;
    await tester.pumpWidget(MaterialApp(
      theme: portalTheme(),
      home: Scaffold(body: HomeSchedule(
        now: today, userId: 'me', services: const [], assignments: const [],
        assignmentsUnavailable: true,
        onOpenAssignment: (_) {}, onCalendar: () {},
        onMySchedule: () {}, onRetry: () => retries++,
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('My assignments'), findsOneWidget);
    expect(find.text('All services'), findsNothing);
    expect(find.text('New service'), findsNothing);
    expect(find.text('Could not load your assignments.'), findsOneWidget);
    expect(find.text('No upcoming assignments for you on this team.'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty assignments show a quiet empty state', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: portalTheme(),
      home: Scaffold(body: HomeSchedule(
        now: today, userId: 'unassigned-user', services: services, assignments: assignments,
        onOpenAssignment: (_) {}, onCalendar: () {},
        onMySchedule: () {}, onRetry: () {},
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming assignments for you on this team.'), findsOneWidget);
    expect(find.text('Drums'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
