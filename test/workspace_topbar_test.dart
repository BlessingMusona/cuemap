import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final desktop in [true, false]) {
    for (final brightness in Brightness.values) {
      testWidgets('toolbar actions work (desktop=$desktop, ${brightness.name})', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop ? const Size(1280, 800) : const Size(320, 720);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        var share = 0;
        var settings = 0;
        var signOut = 0;
        ThemeMode? chosen;

        await tester.pumpWidget(MaterialApp(
          theme: portalTheme(brightness),
          home: Scaffold(
            appBar: WorkspaceTopBar(
              title: 'Home', sectionIcon: Icons.home_outlined,
              appName: 'CueMap Pro', desktop: desktop,
              accountName: 'Blessing Musona', isOwner: true,
              mode: ThemeMode.system,
              onAppearanceChanged: (mode) => chosen = mode,
              onAccountSettings: () => settings++,
              onSignOut: () => signOut++,
              onShare: () => share++,
            ),
          ),
        ));

        await tester.tap(desktop ? find.text('Share app') : find.byTooltip('Share CueMap Pro'));
        expect(share, 1);

        await tester.tap(find.byTooltip('Appearance'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(CheckedPopupMenuItem<ThemeMode>, 'Dark mode'));
        await tester.pumpAndSettle();
        expect(chosen, ThemeMode.dark);

        await tester.tap(find.byTooltip('Account menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.ancestor(of: find.text('Account settings'), matching: find.byWidgetPredicate((w) => w is PopupMenuItem)));
        await tester.pumpAndSettle();
        expect(settings, 1);

        await tester.tap(find.byTooltip('Account menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.ancestor(of: find.text('Sign out'), matching: find.byWidgetPredicate((w) => w is PopupMenuItem)));
        await tester.pumpAndSettle();
        expect(signOut, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
