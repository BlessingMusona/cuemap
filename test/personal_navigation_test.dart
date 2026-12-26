import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cuemap/account_gate.dart' show openPersonalRoadmapsRoute, portalTheme;
import 'package:cuemap/main.dart' show CueMap, newSong;
import 'package:cuemap/cuemap_design.dart';
import 'package:cuemap/cue_dialogs.dart';

const account = 'navigation-test';

Future<SharedPreferences> mountDashboard(WidgetTester tester, Size size,
    {bool hasSong = true}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    '$account:songs': jsonEncode(hasSong ? [
      {
        ...newSong(), 'title':'Morning worship','artist':'Personal artist',
        'sections':[{'section_id':'b47fd239-6855-4e37-bd48-560f52877ee1','type':'Intro','cue':'Piano only','bars':'4'}],
      },
    ] : []),
    '$account:sets': jsonEncode([{'name':'My Sunday','songs':hasSong?[0]:[]}]),
    '$account:abbreviations':jsonEncode({'Refrain':'Rf','Turnaround':'Ta','Verse':'V'}),
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(MaterialApp(
    theme: portalTheme(),
    home: Builder(builder: (context) => Scaffold(
      appBar: AppBar(title: const Text('Worship team dashboard')),
      body: FilledButton(
        onPressed: () => openPersonalRoadmapsRoute(
          context, (back) => CueMap(prefs,userId:account,onBack:back),
        ),
        child: const Text('Open personal roadmaps'),
      ),
    )),
  ));
  return prefs;
}

Future<void> openPersonal(WidgetTester tester) async {
  await tester.tap(find.text('Open personal roadmaps'));
  await tester.pumpAndSettle();
  expect(find.text('Personal workspace'),findsOneWidget);
  final desktop = tester.view.physicalSize.width / tester.view.devicePixelRatio >= workspaceDesktopWidth;
  expect(find.byType(NavigationBar), desktop ? findsNothing : findsOneWidget);
  expect(find.byType(WorkspaceSidebar), desktop ? findsOneWidget : findsNothing);
  expect(find.byType(Drawer),findsNothing);
  expect(find.byType(MaterialApp),findsOneWidget);
}

Future<void> selectNav(WidgetTester tester,String label) async {
  final sidebar = find.byType(WorkspaceSidebar);
  if (sidebar.evaluate().isNotEmpty) {
    await tester.tap(find.byKey(ValueKey('workspace-nav-$label')));
  } else {
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('desktop dashboard button and sidebar Home return to the original navigator', (tester) async {
    final prefs=await mountDashboard(tester,const Size(1440,900));
    await openPersonal(tester);
    expect(find.text('Morning worship'),findsOneWidget);
    await selectNav(tester,'Setlists');
    expect(find.text('My Sunday'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('personal-back-dashboard')));
    await tester.pumpAndSettle();
    expect(find.text('Worship team dashboard'),findsOneWidget);
    await openPersonal(tester);
    await selectNav(tester,'Settings');
    expect(find.text('Section abbreviations'),findsOneWidget);
    await selectNav(tester,'Home');
    expect(find.text('Worship team dashboard'),findsOneWidget);
    final stored=jsonDecode(prefs.getString('$account:songs')!) as List;
    expect(stored.single['title'],'Morning worship');
    expect(tester.takeException(),isNull);
  });

  testWidgets('personal dialogs use the existing navigator and do not pop the workspace', (tester) async {
    await mountDashboard(tester,const Size(1280,800));
    await openPersonal(tester);
    await selectNav(tester,'Setlists');
    await tester.tap(find.text('New setlist'));
    await tester.pumpAndSettle();
    expect(find.text('Setlist name'),findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Personal setlists'),findsWidgets);
    expect(find.byType(MaterialApp),findsOneWidget);
    await selectNav(tester,'Home');
    expect(find.text('Worship team dashboard'),findsOneWidget);
  });

  testWidgets('phone navigation has no drawer, can open editor, and can return Home', (tester) async {
    await mountDashboard(tester,const Size(390,844));
    await openPersonal(tester);
    await tester.tap(find.text('Morning worship'));
    await tester.pumpAndSettle();
    expect(find.text('Song information'),findsOneWidget);
    expect(find.byType(NavigationBar),findsOneWidget);
    await selectNav(tester,'Roadmaps');
    expect(find.text('Morning worship'),findsOneWidget);
    await selectNav(tester,'Home');
    expect(find.text('Worship team dashboard'),findsOneWidget);
    await openPersonal(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Worship team dashboard'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('cue properties dialog is available and edits are saved', (tester) async {
    final prefs=await mountDashboard(tester,const Size(1280,800));
    await openPersonal(tester);
    await tester.tap(find.text('Morning worship'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open sequence'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Section properties').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit cues and bars'));
    await tester.pumpAndSettle();
    expect(find.text('Intro • Musical cues'),findsOneWidget);
    final cue=find.descendant(of:find.byType(CueDialog),matching:find.byType(TextField)).first;
    await tester.enterText(cue,'Full band');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    await selectNav(tester,'Home');
    final stored=jsonDecode(prefs.getString('$account:songs')!) as List;
    expect(stored.single['sections'][0]['cue'],'Full band');
    expect(find.text('Worship team dashboard'),findsOneWidget);
  });

  testWidgets('empty library opens a new roadmap and keeps existing per-user storage', (tester) async {
    final prefs=await mountDashboard(tester,const Size(1280,800),hasSong:false);
    await openPersonal(tester);
    expect(find.text('No personal roadmaps yet'),findsOneWidget);
    await tester.tap(find.text('New roadmap'));
    await tester.pumpAndSettle();
    expect(find.text('Song information'),findsOneWidget);
    final title=find.byType(TextFormField).first;
    await tester.enterText(title,'Local arrangement');
    await tester.pumpAndSettle();
    await selectNav(tester,'Home');
    final stored=jsonDecode(prefs.getString('$account:songs')!) as List;
    expect(stored.single['title'],'Local arrangement');
    await openPersonal(tester);
    expect(find.text('Local arrangement'),findsOneWidget);
  });
}
