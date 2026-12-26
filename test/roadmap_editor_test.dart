import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cuemap/main.dart';

Map<String, dynamic> arrangement() => {
  ...newSong(),
  'title': 'Sunday arrangement',
  'sections': [
    {
      'section_id': 'b47fd239-6855-4e37-bd48-560f52877ee1',
      'type': 'Intro',
      'cue': 'Piano only',
      'bars': '4',
    },
  ],
};

Future<void> openEditor(
  WidgetTester tester, {
  required Future<String> Function(Map<String, dynamic>) save,
  String? id = 'roadmap-1',
  bool editable = true,
  Size size = const Size(1280, 800),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<Object?>(
              builder: (_) => CueMap(
                prefs,
                userId: 'test',
                sharedSong: arrangement(),
                sharedEditable: editable,
                roadmapId: id,
                onSharedSave: save,
              ),
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('edit, undo, redo and save stay in the editor', (tester) async {
    final saved = <Map<String, dynamic>>[];
    await openEditor(tester, save: (data) async {
      saved.add(data);
      return 'roadmap-1';
    });
    expect(find.text('Saved to team'), findsOneWidget);
    expect(find.text('Section details'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Full band');
    await tester.pump();
    expect(find.text('Unsaved team changes'), findsOneWidget);
    await tester.tap(find.byTooltip('Undo arrangement change'));
    await tester.pumpAndSettle();
    expect(find.text('Piano only'), findsOneWidget);
    expect(find.text('Saved to team'), findsOneWidget);
    await tester.tap(find.byTooltip('Redo arrangement change'));
    await tester.pumpAndSettle();
    expect(find.text('Full band'), findsOneWidget);
    await tester.tap(find.text('Save to team'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    expect(saved.first['sections'][0]['cue'], 'Full band');
    expect(find.text('Saved to team'), findsOneWidget);
    expect(find.text('Section details'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Build');
    // Let the edited state rebuild the previously disabled Save button.
    await tester.pump();
    expect(find.text('Unsaved team changes'), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save to team')).onPressed, isNotNull);
    await tester.tap(find.text('Save to team'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(2));
    expect(saved.first['sections'][0]['cue'], 'Full band');
    expect(saved.last['sections'][0]['cue'], 'Build');
  });

  testWidgets('newly saved arrangement enables personal notes', (tester) async {
    await openEditor(tester, id: null, save: (_) async => 'new-roadmap');
    expect(find.byTooltip('My personal notes (saved roadmap)'), findsNothing);
    await tester.tap(find.text('Save to team'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('My personal notes (saved roadmap)'), findsOneWidget);
    expect(find.text('Saved to team'), findsOneWidget);
  });

  testWidgets('save error leaves the draft and guards back', (tester) async {
    await openEditor(tester, save: (_) async => throw StateError('Revision conflict'));
    await tester.enterText(find.byType(TextFormField).first, 'Keep this cue');
    await tester.pump();
    expect(find.text('Unsaved team changes'), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save to team')).onPressed, isNotNull);
    await tester.tap(find.text('Save to team'));
    await tester.pumpAndSettle();
    expect(find.text('Keep this cue'), findsOneWidget);
    expect(find.text('Copy draft'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Keep editing'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Keep this cue'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('view-only roadmap never exposes shared editing', (tester) async {
    int writes = 0;
    await openEditor(tester, editable: false, save: (_) async {
      writes++;
      return 'roadmap-1';
    }, size: const Size(390, 844));
    expect(find.text('Piano only (4 bars)'), findsOneWidget);
    expect(find.text('Save to team'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Sequence builder'), findsNothing);
    expect(writes, 0);
  });

  testWidgets('small screen retains sequence builder and cue fields', (tester) async {
    await openEditor(tester, size: const Size(390, 844), save: (_) async => 'roadmap-1');
    expect(find.text('Section details'), findsNothing);
    expect(find.text('Sequence builder'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
