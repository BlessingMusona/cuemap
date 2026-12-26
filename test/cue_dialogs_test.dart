import 'package:cuemap/cue_dialogs.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/team_account_creation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void _window(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  testWidgets('create account validates, selects permissions and returns the same request', (tester) async {
    _window(tester, const Size(1280, 900));
    TeamAccountRequest? request;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Builder(builder: (context) => Scaffold(
      body: Center(child: FilledButton(
        onPressed: () async => request = await askTeamAccount(context, 'Chapel 2026-27'),
        child: const Text('Open account form'),
      )),
    ))));
    await tester.tap(find.text('Open account form'));
    await tester.pumpAndSettle();
    expect(find.byType(CueDialogHeader), findsOneWidget);
    expect(find.text('Chapel 2026-27'), findsOneWidget);
    expect(tester.widget<CuePermissionPicker>(find.byType(CuePermissionPicker)).value, 'viewer');

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name of 1–80 characters.'), findsOneWidget);
    expect(find.text('Use 3–32 letters, digits or underscores.'), findsOneWidget);
    expect(request, isNull);

    await tester.enterText(find.byKey(const ValueKey('create-team-display-name')), ' Worship Member ');
    await tester.enterText(find.byKey(const ValueKey('create-team-username')), ' Member_123 ');
    final admin = find.byKey(const ValueKey('cue-permission-admin'));
    await tester.ensureVisible(admin);
    await tester.tap(admin);
    await tester.pumpAndSettle();
    expect(find.text('Administrators can manage members, songs and services in this team.'), findsOneWidget);
    expect(tester.widget<CuePermissionPicker>(find.byType(CuePermissionPicker)).value, 'admin');

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(request?.username, 'member_123');
    expect(request?.displayName, 'Worship Member');
    expect(request?.permission, 'admin');
    expect(find.byType(CueDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account form scrolls on a narrow dark-mode phone', (tester) async {
    _window(tester, const Size(390, 640));
    await tester.pumpWidget(MaterialApp(theme: portalTheme(Brightness.dark), home: Builder(builder: (context) => Scaffold(
      body: Center(child: FilledButton(
        onPressed: () => askTeamAccount(context, 'A worship team with a longer name'),
        child: const Text('Open account form'),
      )),
    ))));
    await tester.tap(find.text('Open account form'));
    await tester.pumpAndSettle();
    // Simulate a software keyboard. The footer remains available and the
    // header/form can scroll instead of overflowing.
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    final editor = find.byKey(const ValueKey('cue-permission-editor'));
    await tester.ensureVisible(editor);
    await tester.tap(editor);
    await tester.pumpAndSettle();
    expect(tester.widget<CuePermissionPicker>(find.byType(CuePermissionPicker)).value, 'editor');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(CueDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('credential handoff still uses the one-time success dialog', (tester) async {
    _window(tester, const Size(800, 720));
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Builder(builder: (context) => Scaffold(
      body: FilledButton(
        onPressed: () => showTeamAccountCredentials(context, const TeamAccountCredentials('test_member', 'test-initial-password')),
        child: const Text('Open credentials'),
      ),
    ))));
    await tester.tap(find.text('Open credentials'));
    await tester.pumpAndSettle();
    expect(tester.widget<CueDialog>(find.byType(CueDialog)).tone, CueDialogTone.success);
    expect(find.text('test_member'), findsOneWidget);
    expect(find.text('test-initial-password'), findsOneWidget);
    expect(find.text('Copy credentials'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(CueDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmation and choice dialogs retain their original route result', (tester) async {
    _window(tester, const Size(1100, 720));
    String? result;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(), home: Builder(builder: (context) => Scaffold(
      body: Column(children: [
        FilledButton(
          onPressed: () async => result = await showDialog<String>(context: context, builder: (ctx) => CueDialog(
            title: const Text('Confirm'),
            content: const Text('Confirm the change?'),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx, 'confirmed'), child: const Text('Yes'))],
          )),
          child: const Text('Open confirmation'),
        ),
        FilledButton(
          onPressed: () async => result = await showDialog<String>(context: context, builder: (ctx) => CueChoiceDialog(
            title: const Text('Choose a team'),
            children: [SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'chosen'), child: const Text('Team A'))],
          )),
          child: const Text('Open choices'),
        ),
      ]),
    ))));
    await tester.tap(find.text('Open confirmation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(result, 'confirmed');
    await tester.tap(find.text('Open choices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Team A'));
    await tester.pumpAndSettle();
    expect(result, 'chosen');
    expect(tester.takeException(), isNull);
  });
}
