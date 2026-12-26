import 'package:cuemap/app_info.dart';
import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/team_account_creation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('team username follows the existing CueMap account format', () {
    expect(validateTeamUsername(' Member_123 '), isNull);
    expect(validateTeamUsername('x'), isNotNull);
    expect(validateTeamUsername('with spaces'), isNotNull);
    expect(validateTeamUsername('someone@example.com'), isNotNull);
  });

  test('missing credentials fail closed', () {
    expect(() => TeamAccountCredentials.fromResponse({'username': 'member'}), throwsStateError);
    final credentials = TeamAccountCredentials.fromResponse({'username': 'member', 'initial_password': 'example-initial-password'});
    expect(credentials.username, 'member');
  });

  testWidgets('Share and About work without owner or admin context', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: const ShareCueMapPage()));
    expect(find.text(cueMapPublicUrl), findsOneWidget);
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text('Copy invitation message'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: const AboutCueMapPage()));
    expect(find.byType(CueWaveLogo), findsOneWidget);
    expect(find.text(cueMapCopyright), findsOneWidget);
    expect(find.text(cueMapDeveloper), findsOneWidget);
    expect(find.text(cueMapPublisher), findsOneWidget);
    expect(find.text(cueMapAppName), findsOneWidget);
    expect(find.text('Publisher'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact rail is navigable by stable key', (tester) async {
    int selected = 0;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(Brightness.dark), home: Scaffold(
      body: Row(children: [
        WorkspaceSidebar(title: 'CueMap', compact: true,
          destinations: const [
            WorkspaceDestination('Home', Icons.home_outlined),
            WorkspaceDestination('Services', Icons.event_outlined),
          ],
          selectedIndex: 0, onSelected: (value) => selected = value),
        const Expanded(child: SizedBox()),
      ]),
    )));
    expect(find.byType(CueWaveLogo), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('workspace-nav-Services')));
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });

  for (final compact in [true, false]) {
    testWidgets('Settings stays pinned at bottom on tall and short windows (compact=$compact)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var selected = 0;
      await tester.pumpWidget(MaterialApp(theme: portalTheme(Brightness.dark), home: Scaffold(
        body: Row(children: [
          WorkspaceSidebar(title: cueMapAppName, compact: compact,
            destinations: const [
              WorkspaceDestination('Home', Icons.home_outlined),
              WorkspaceDestination('Services', Icons.event_outlined),
              WorkspaceDestination('Songs', Icons.music_note),
              WorkspaceDestination('Teams', Icons.groups_outlined),
              WorkspaceDestination('Live', Icons.sensors),
              WorkspaceDestination('Personal', Icons.edit_note),
              WorkspaceDestination('Settings', Icons.settings_outlined),
            ],
            bottomDestinationIndex: 6, selectedIndex: 0, onSelected: (value) => selected = value),
          const Expanded(child: SizedBox()),
        ]),
      )));
      final settings = find.byKey(const ValueKey('workspace-nav-Settings'));
      final rail = find.byType(WorkspaceSidebar);
      for (final height in [800.0, 350.0]) {
        tester.view.physicalSize = Size(1200, height);
        await tester.pumpAndSettle();
        expect(settings, findsOneWidget);
        final distance = tester.getRect(rail).bottom - tester.getRect(settings).bottom;
        expect(distance, inInclusiveRange(0, 24));
        await tester.tap(settings);
        expect(selected, 6);
        expect(tester.takeException(), isNull);
      }
    });
  }

}
