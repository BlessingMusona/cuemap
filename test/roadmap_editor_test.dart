import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cuemap/main.dart';
import 'package:cuemap/cue_dialogs.dart';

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
  bool allowEdit = false,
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
                allowSharedEdit: allowEdit,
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
    expect(find.text('Changes pending • Autosave'), findsOneWidget);
    await tester.tap(find.byTooltip('Undo arrangement change'));
    await tester.pumpAndSettle();
    expect(find.text('Piano only'), findsOneWidget);
    expect(find.text('Saved to team'), findsOneWidget);
    await tester.tap(find.byTooltip('Redo arrangement change'));
    await tester.pumpAndSettle();
    expect(find.text('Full band'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    expect(saved.first['sections'][0]['cue'], 'Full band');
    expect(find.text('Saved to team'), findsOneWidget);
    expect(find.text('Section details'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Build');
    // Let the edited state rebuild the previously disabled Save button.
    await tester.pump();
    expect(find.text('Changes pending • Autosave'), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save now')).onPressed, isNotNull);
    // Leaving flushes a pending edit without requiring a manual Save.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(saved, hasLength(2));
    expect(saved.first['sections'][0]['cue'], 'Full band');
    expect(saved.last['sections'][0]['cue'], 'Build');
  });

  testWidgets('newly saved arrangement enables personal notes', (tester) async {
    await openEditor(tester, id: null, save: (_) async => 'new-roadmap');
    expect(find.byTooltip('My personal notes (saved roadmap)'), findsNothing);
    await tester.tap(find.text('Save now'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('My personal notes (saved roadmap)'), findsOneWidget);
    expect(find.text('Saved to team'), findsOneWidget);
  });

  testWidgets('save error leaves the draft and guards back', (tester) async {
    await openEditor(tester, save: (_) async => throw StateError('Revision conflict'));
    await tester.enterText(find.byType(TextFormField).first, 'Keep this cue');
    await tester.pump();
    expect(find.text('Changes pending • Autosave'), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save now')).onPressed, isNotNull);
    await tester.pump(const Duration(seconds: 1));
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
    expect(find.text('Save now'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Edit roadmap'), findsNothing);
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
  testWidgets('authorized viewer can open the editor from a roadmap preview', (tester) async {
    await openEditor(tester, editable: false, allowEdit: true, save: (_) async => 'roadmap-1',
      size: const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('roadmap-enable-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Edit roadmap'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sequence builder'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('numbered palette works at ${size.width}px and autosaves on Done', (tester) async {
      final saved = <Map<String, dynamic>>[];
      await openEditor(tester, size: size, save: (value) async {
        saved.add(value);
        return 'roadmap-1';
      });
      await tester.tap(find.widgetWithText(FilledButton, 'Sequence builder'));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      Finder inDialog(Key key) => find.descendant(of: dialog, matching: find.byKey(key));
      await tester.tap(inDialog(const ValueKey('section-choice-Verse 2')));
      await tester.pump();
      await tester.tap(inDialog(const ValueKey('section-number-Verse')));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byType(CueDialog), matching: find.byType(TextField)), '12');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add section'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(saved, hasLength(1));
      final sections = saved.single['sections'] as List;
      expect(sections.map((item) => item['type']), ['Intro', 'Verse 2', 'Verse 12']);
      expect(sections.first['section_id'], arrangement()['sections'][0]['section_id']);
      expect(sections.first['cue'], 'Piano only');
      expect(sections.map((item) => item['section_id']).toSet(), hasLength(3));
      expect(find.text('Saved to team'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

}
