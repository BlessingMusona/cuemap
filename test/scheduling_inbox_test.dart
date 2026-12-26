import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/schedule_data.dart';
import 'package:cuemap/scheduling_inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ScheduleData _data({bool empty = false}) => ScheduleData(
  teamId: 'team', teamName: 'Team', creatorId: 'owner', userId: 'member',
  isOwner: false, members: [], assignments: [], availability: [], rehearsals: [],
  services: [
    ScheduleService({'id': 'service', 'name': 'Sunday service', 'service_date': '2027-01-06'}),
  ],
  notifications: empty ? [] : [
    ScheduleNotification({'id': 'new', 'service_id': 'service', 'kind': 'assignment',
      'title': 'New invitation', 'detail': 'Sunday service · Keys',
      'created_at': '2026-12-25T15:00:00Z', 'read_at': null}),
    ScheduleNotification({'id': 'read', 'service_id': 'missing', 'kind': 'service_change',
      'title': 'Old service update', 'detail': 'Service changed',
      'created_at': '2026-12-24T15:00:00Z', 'read_at': '2026-12-25T15:00:00Z'}),
  ],
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('inbox actions and unread state are preserved (${brightness.name})', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = brightness == Brightness.light
        ? const Size(1100, 800) : const Size(360, 760);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var marked = false;
      String? opened;
      await tester.pumpWidget(MaterialApp(
        theme: portalTheme(brightness),
        home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [
          SchedulingInbox(data: _data(), now: DateTime(2026, 12, 25),
            onOpenService: (id) => opened = id, onMarkAllRead: () => marked = true),
        ])),
      ));
      expect(find.text('Nothing scheduled for you'), findsOneWidget);
      expect(find.text('Unread'), findsOneWidget);
      final valid = find.byKey(const ValueKey('schedule-notification-new'));
      await tester.ensureVisible(valid);
      await tester.tap(valid);
      expect(opened, 'service');
      final missing = find.byKey(const ValueKey('schedule-notification-read'));
      await tester.ensureVisible(missing);
      await tester.tap(missing);
      expect(opened, 'service');
      await tester.ensureVisible(find.text('Mark all read'));
      await tester.tap(find.text('Mark all read'));
      expect(marked, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty inbox has no mark read action', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: portalTheme(),
      home: Scaffold(body: ListView(children: [
        SchedulingInbox(data: _data(empty: true), now: DateTime(2026, 12, 25),
          onOpenService: (_) {}, onMarkAllRead: () {}),
      ])),
    ));
    expect(find.text('No notifications'), findsOneWidget);
    expect(find.text('Mark all read'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
