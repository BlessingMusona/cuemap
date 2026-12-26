import 'dart:ui' show PointerDeviceKind;

import 'package:cuemap/app_info.dart';
import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/home_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _destinations = [
  WorkspaceDestination('Home', Icons.home_outlined),
  WorkspaceDestination('Services', Icons.event_outlined),
  WorkspaceDestination('Songs', Icons.library_music_outlined),
  WorkspaceDestination('Teams', Icons.groups_outlined),
  WorkspaceDestination('Live worship', Icons.sensors),
  WorkspaceDestination('Personal', Icons.edit_note),
  WorkspaceDestination('Settings', Icons.settings_outlined),
];

void _resize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  testWidgets('persistent labeled sidebar surrounds pushed About and Share routes', (tester) async {
    _resize(tester, const Size(1848, 1040));
    final navKey = GlobalKey<NavigatorState>();
    final routes = WorkspaceRouteTracker();
    var navigatedHome = false;

    await tester.pumpWidget(MaterialApp(
      theme: portalTheme(),
      navigatorKey: navKey,
      navigatorObservers: [routes],
      builder: (context, child) => WorkspaceShell(
        sidebar: (width) => WorkspaceSidebar(
          title: cueMapAppName, width: width, destinations: _destinations,
          selectedIndex: 0, bottomDestinationIndex: 6,
          onSelected: (i) async {
            if (await routes.returnToRoot(navKey.currentState!)) navigatedHome = i == 0;
          },
        ),
        child: child!,
      ),
      home: Builder(builder: (context) => Scaffold(body: Center(child: FilledButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutCueMapPage())),
        child: const Text('Open about'),
      )))),
    ));

    await tester.tap(find.text('Open about'));
    await tester.pumpAndSettle();
    final rail = find.byType(WorkspaceSidebar);
    expect(rail, findsOneWidget);
    expect(find.text('Services'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    final about = find.byType(AboutCueMapPage);
    final logo = find.descendant(of: about, matching: find.byType(CueWaveLogo));
    final body = find.descendant(of: about, matching: find.byType(WorkspaceCenteredPage));
    expect(tester.getSize(logo), const Size(120, 120));
    expect(tester.getCenter(logo).dx, closeTo(tester.getCenter(body).dx, 1));
    expect(tester.getRect(rail).bottom - tester.getRect(find.byKey(const ValueKey('workspace-nav-Settings'))).bottom,
        inInclusiveRange(0, 24));

    // Collapse in a pushed route. The same page remains on the Navigator.
    final expandedWidth = tester.getSize(rail).width;
    await tester.tap(find.byKey(const ValueKey('workspace-sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getSize(rail).width, lessThan(expandedWidth));
    expect(find.byType(AboutCueMapPage), findsOneWidget);
    expect(find.text('Services'), findsNothing);
    final servicesItem = find.byKey(const ValueKey('workspace-nav-Services'));
    expect(servicesItem, findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(servicesItem));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('Services', findRichText: true), findsOneWidget); // Hover hint in root overlay.
    await mouse.removePointer();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getSize(rail).width, expandedWidth);

    await tester.tap(find.text('Share CueMap Pro'));
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(find.text(cueMapPublicUrl), findsOneWidget);

    // An unmaximized desktop window still shows the navigation and active route.
    tester.view.physicalSize = const Size(927, 1000);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(find.text(cueMapPublicUrl), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('workspace-nav-Home')));
    await tester.pumpAndSettle();
    expect(navigatedHome, isTrue);
    expect(find.text('Open about'), findsOneWidget);
    expect(rail, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global navigation respects a guarded editor and modal dialog', (tester) async {
    _resize(tester, const Size(1280, 800));
    final navKey = GlobalKey<NavigatorState>();
    final tracker = WorkspaceRouteTracker();
    var blocked = 0;
    bool? left;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navKey, navigatorObservers: [tracker],
      builder: (context, child) => WorkspaceShell(
        sidebar: (width) => WorkspaceSidebar(
          width: width, title: cueMapAppName, destinations: _destinations,
          selectedIndex: 1, bottomDestinationIndex: 6,
          onSelected: (_) async { left = await tracker.returnToRoot(navKey.currentState!); },
        ),
        child: child!,
      ),
      home: Builder(builder: (context) => Scaffold(body: FilledButton(
        child: const Text('Editor'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) { if (!didPop) blocked++; },
          child: const Scaffold(body: Text('Unsaved editor')),
        ))),
      ))),
    ));
    await tester.tap(find.text('Editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-nav-Home')));
    await tester.pumpAndSettle();
    expect(blocked, 1);
    expect(left, isFalse);
    expect(find.text('Unsaved editor'), findsOneWidget);

    final modal = showDialog<void>(
      context: tester.element(find.text('Unsaved editor')),
      builder: (_) => const AlertDialog(title: Text('Keep editing?')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-nav-Home')));
    await tester.pumpAndSettle();
    expect(find.text('Keep editing?'), findsOneWidget);
    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    await modal;
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard expands into two columns and keeps real calendar actions', (tester) async {
    _resize(tester, const Size(1600, 1000));
    var opened = '';
    var calendarOpened = false;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Scaffold(body: HomeDashboard(
      heading: const WorkspaceHeading('Welcome back, Blessing', large: true),
      nextService: const WorkspacePanel(child: Text('Next service panel')),
      agenda: const WorkspacePanel(child: Text('Service agenda')),
      calendar: DashboardCalendar(today: DateTime(2026,12,25), services: [
        DashboardCalendarService(name: 'Jterm Chapel', team: 'Chapel', date: DateTime(2027,1,6), onOpen: () => opened = 'first'),
        DashboardCalendarService(name: '25 Jan Chapel', team: 'Chapel', date: DateTime(2027,1,25), onOpen: () => opened = 'second'),
      ], onOpenCalendar: () => calendarOpened = true),
      teams: const WorkspacePanel(child: Text('My worship teams')),
    ))));
    expect(tester.getTopLeft(find.byType(DashboardCalendar)).dx,
      greaterThan(tester.getTopLeft(find.text('Next service panel')).dx + 500));
    expect(find.text('Upcoming services'), findsNothing);
    expect(find.text('Songs in upcoming setlists'), findsNothing);
    expect(find.text('Quick actions'), findsNothing);
    await tester.tap(find.text('25'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25 Jan Chapel'));
    expect(opened, 'second');
    await tester.tap(find.text('Full calendar'));
    expect(calendarOpened, isTrue);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming services on this date.'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(DashboardCalendar), 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
