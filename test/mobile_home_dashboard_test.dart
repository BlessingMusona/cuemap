import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/home_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 600.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('mobile dashboard uses compact home at $width in ${brightness.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        String? opened;
        final today = DateTime(2026, 12, 26);
        await tester.pumpWidget(MaterialApp(
          theme: portalTheme(brightness),
          home: Scaffold(
            appBar: WorkspaceTopBar(
              title: 'Home', sectionIcon: Icons.home_outlined,
              appName: 'CueMap Pro', desktop: false, accountName: 'Blessing Musona',
              isOwner: true, mode: ThemeMode.system,
              activeTeamName: 'Chapel 2026-27',
              onSwitchTeam: () => opened = 'switch',
              onAppearanceChanged: (_) {}, onAccountSettings: () {},
              onSignOut: () {}, onShare: () {},
            ),
            body: HomeDashboard(
              heading: const Text('Desktop heading'),
              nextService: const Text('Desktop next service'),
              agenda: const Text('Desktop agenda'),
              calendar: const Text('Desktop calendar'),
              teams: const Text('Desktop teams'),
              mobile: MobileHomeDashboard(
                firstName: 'Blessing', today: today,
                services: [
                  DashboardServiceSummary(name: 'Jterm Chapel', date: DateTime(2027, 1, 6), songCount: 2,
                    onOpen: () => opened = 'service', onSchedule: () => opened = 'team schedule',
                    onFlow: () => opened = 'flow'),
                  DashboardServiceSummary(name: '25 Jan Chapel', date: DateTime(2027, 1, 25), songCount: 0,
                    onOpen: () => opened = 'agenda'),
                ],
                onAllServices: () => opened = 'all',
                onMySchedule: () => opened = 'my schedule',
                onCalendar: () => opened = 'calendar',
                onOpenSetlists: () {},
                onCreate: () => opened = 'create',
                needsSetlist: 1, onReviewSetlist: () => opened = 'review',
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Hi, Blessing'), findsOneWidget);
        expect(find.byKey(const ValueKey('active-team-name')), findsOneWidget);
        expect(find.text('Desktop calendar'), findsNothing);
        expect(find.text('Quick actions'), findsNothing);
        expect(find.byTooltip('Appearance'), findsNothing);
        expect(find.byTooltip('Account menu'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('switch-team-portal')));
        expect(opened, 'switch');
        await tester.tap(find.byKey(const ValueKey('mobile-home-new-service')));
        expect(opened, 'create');
        await tester.tap(find.byKey(const ValueKey('mobile-home-open-service')));
        expect(opened, 'service');
        final scroll = find.descendant(of: find.byKey(const ValueKey('mobile-home-scroll')),
            matching: find.byType(Scrollable));
        Future<void> open(Finder finder, String expected) async {
          await tester.scrollUntilVisible(finder, 180, scrollable: scroll);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
          expect(opened, expected);
        }
        await open(find.byKey(const ValueKey('mobile-home-team-schedule')), 'team schedule');
        await open(find.byKey(const ValueKey('mobile-home-service-flow')), 'flow');
        await open(find.text('25 Jan Chapel'), 'agenda');
        await open(find.byKey(const ValueKey('mobile-home-review-setlist')), 'review');
        await open(find.byKey(const ValueKey('mobile-home-my-schedule')), 'my schedule');
        await open(find.byKey(const ValueKey('mobile-home-calendar')), 'calendar');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('members without planned services can open setlists without creation privileges', (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Scaffold(
      body: MobileHomeDashboard(firstName: 'Member', today: DateTime(2027,1,1), services: const [],
        onAllServices: () {}, onMySchedule: () {}, onCalendar: () {}, onOpenSetlists: () => opened = true),
    )));
    await tester.pumpAndSettle();
    expect(find.text('No upcoming services'), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-home-new-service')), findsNothing);
    await tester.tap(find.text('Open setlists'));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide dashboard shows redesigned desktop columns', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    String? opened;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Scaffold(body: HomeDashboard(
      heading: const Text('Old desktop heading'), nextService: const Text('Old desktop next'),
      agenda: const Text('Old desktop agenda'), calendar: const Text('Old desktop calendar'),
      teams: const Text('Old desktop teams'), mobile: const Text('Phone dashboard'),
      desktop: DesktopHomeDashboard(
        firstName: 'Blessing', today: DateTime(2026, 12, 26),
        services: [
          DashboardServiceSummary(name: 'Jterm Chapel', date: DateTime(2027, 1, 6),
            songCount: 2, onOpen: () => opened = 'service'),
          DashboardServiceSummary(name: '25 Jan Chapel', date: DateTime(2027, 1, 25),
            songCount: 0, onOpen: () => opened = 'agenda'),
        ],
        calendar: const Text('Desktop calendar'),
        onAllServices: () {}, onMySchedule: () => opened = 'schedule', onOpenSetlists: () {},
      ),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Old desktop heading'), findsNothing);
    expect(find.text('Desktop calendar'), findsOneWidget);
    expect(find.text('Phone dashboard'), findsNothing);
    expect(tester.getTopLeft(find.text('Desktop calendar')).dx,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('desktop-home-next-service'))).dx));
    await tester.tap(find.byKey(const ValueKey('desktop-home-open-service')));
    expect(opened, 'service');
    await tester.tap(find.byKey(const ValueKey('desktop-home-my-schedule')));
    expect(opened, 'schedule');
    expect(tester.takeException(), isNull);
  });

  testWidgets('integrated home header restores the team bar on a nested route', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final navigator = GlobalKey<NavigatorState>();
    final changed = ValueNotifier<int>(0);
    addTearDown(changed.dispose);
    // Use a navigator observer callback to rebuild the shell, as Portal does.
    final routes = WorkspaceRouteTracker(onChanged: () {
      WidgetsBinding.instance.addPostFrameCallback((_) { changed.value++; });
    });
    expect(routes.rootPageVisible, isTrue);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      navigatorObservers: [routes],
      builder: (_, child) => ValueListenableBuilder<int>(
        valueListenable: changed,
        builder: (_, value, __) => WorkspaceShell(
          integrateHomeHeader: routes.rootPageVisible,
          header: const SizedBox(height: 44, child: Center(child: Text('Persistent team bar'))),
          sidebar: (_) => const SizedBox(width: 188),
          child: child!,
        ),
      ),
      home: Builder(builder: (context) => Scaffold(body: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Center(child: Text('Service detail'))),
        )),
        child: const Text('Open detail'),
      ))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Persistent team bar'), findsNothing);
    await tester.tap(find.text('Open detail'));
    await tester.pumpAndSettle();
    expect(find.text('Persistent team bar'), findsOneWidget);
    expect(find.text('Service detail'), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Persistent team bar'), findsNothing);
    expect(find.text('Open detail'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

}
