import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const destinations = [
  WorkspaceDestination('Home', Icons.home_outlined),
  WorkspaceDestination('Services', Icons.event_outlined),
  WorkspaceDestination('Songs', Icons.library_music_outlined),
  WorkspaceDestination('Teams', Icons.groups_outlined),
  WorkspaceDestination('More', Icons.settings_outlined),
];

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('desktop sidebar works in ${brightness.name} theme', (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var selected = 0;
      await tester.pumpWidget(MaterialApp(
        theme: portalTheme(brightness),
        home: Scaffold(body: Row(children: [
          WorkspaceSidebar(title: 'CueMap', contextLabel: 'Worship workspace',
            destinations: destinations, selectedIndex: selected,
            onSelected: (value) => selected = value),
          const Expanded(child: WorkspacePage(children: [
            WorkspaceHeading('Overview', large: true, subtitle: 'Your upcoming worship services'),
          ])),
        ])),
      ));
      await tester.tap(find.byKey(const ValueKey('workspace-nav-Services')));
      expect(selected, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('phone layout and bottom navigation in ${brightness.name} theme', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var selected = 0;
      await tester.pumpWidget(MaterialApp(
        theme: portalTheme(brightness),
        home: Scaffold(
          body: WorkspacePage(children: [
            WorkspaceHeading('A long service planning heading', large: true,
              subtitle: 'A long team name that needs to wrap correctly on mobile.',
              action: FilledButton(onPressed: () {}, child: const Text('New service'))),
            const SizedBox(height: 16),
            WorkspacePanel(child: WorkspaceAction(icon: Icons.library_music_outlined,
              title: 'Song library', subtitle: 'Shared arrangements', onTap: () {})),
          ]),
          bottomNavigationBar: WorkspaceBottomNav(destinations: destinations,
            selectedIndex: selected, onSelected: (value) => selected = value),
        ),
      ));
      await tester.tap(find.text('Services'));
      expect(selected, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
