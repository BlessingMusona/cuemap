import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/workspace_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('phone navigation keeps Live accessible with More for other sections', () {
    expect(mobileNavigationPage(3), 5);
    expect(mobileNavigationIndex(5), 3);
    expect(mobileNavigationPage(4), 4);
    expect(mobileNavigationIndex(3), 4);
    expect(workspaceCompactRail(188), isTrue);
    expect(workspaceCompactRail(224), isFalse);
  });

  testWidgets('landscape and phone content reflows rather than clipping', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(840, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const primary = ValueKey('primary'), secondary = ValueKey('secondary');
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: WorkspaceSplit(
        primary: SizedBox(key: primary, height: 100),
        secondary: SizedBox(key: secondary, height: 100),
      )),
    )));
    expect(tester.getTopLeft(find.byKey(secondary)).dx,
      greaterThan(tester.getTopLeft(find.byKey(primary)).dx));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(secondary)).dy,
      greaterThan(tester.getBottomLeft(find.byKey(primary)).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling tabs keep stable IDs with role-specific tabs absent', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var selected = 7;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, update) => WorkspaceSectionTabs(
        tabs: const [
          WorkspaceTab(7, 'My schedule', Icons.person_outline),
          WorkspaceTab(0, 'Team plan', Icons.event_outlined),
          WorkspaceTab(1, 'Calendar', Icons.calendar_month_outlined),
          WorkspaceTab(6, 'History', Icons.history),
        ],
        selected: selected, onSelected: (id) => update(() { selected = id; }),
      ),
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-tab-0')));
    await tester.pumpAndSettle();
    expect(selected, 0);
    expect(tester.takeException(), isNull);
  });
}
