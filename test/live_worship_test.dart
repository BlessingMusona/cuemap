import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/live_session.dart';
import 'package:cuemap/live_worship.dart';

List<LiveSong> songs() => [
  LiveSong(
    roadmapId: 'a', title: 'Opening song', key: 'D', time: '4/4',
    cues: const [
      LiveCue(type: 'Intro', instructions: 'Piano only', bars: '4', sectionId: 'same-id'),
      LiveCue(type: 'Turnaround', instructions: 'Build into chorus', bars: '2', sectionId: 'a2'),
    ],
  ),
  LiveSong(
    roadmapId: 'b', title: 'Second song', key: 'G',
    cues: const [
      LiveCue(type: 'Refrain', instructions: 'Full band', sectionId: 'same-id'),
    ],
  ),
];

Future<void> loadPage(
  WidgetTester tester, {
  required LiveNotesLoader load,
  Size size = const Size(390, 844),
  Stream<bool>? sessionValid,
  List<LiveSong>? snapshot,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: LiveWorshipPage(
      serviceName: 'Sunday service',
      songs: snapshot ?? songs(),
      abbreviations: const {'Intro': 'I', 'Turnaround': 'Ta', 'Refrain': 'Rf'},
      loadNotes: load,
      sessionValid: sessionValid,
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('stage preview follows the cursor and never shows next-cue notes', (tester) async {
    await loadPage(tester, size: const Size(1280, 800),
      load: (id) async => id == 'a'
          ? {'same-id': 'Current private note', 'a2': 'Next private note'}
          : {'same-id': 'Second song private note'});
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enter focus mode'));
    await tester.pumpAndSettle();
    final current = find.byKey(const ValueKey('stage-current'));
    final next = find.byKey(const ValueKey('stage-next'));
    expect(find.descendant(of: current, matching: find.text('Piano only')), findsOneWidget);
    expect(find.descendant(of: current, matching: find.text('Current private note')), findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('Build into chorus')), findsOneWidget);
    expect(find.text('Next private note'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('stage-jump-1')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: current, matching: find.text('Build into chorus')), findsOneWidget);
    expect(find.text('Current private note'), findsNothing);
    expect(find.text('Next private note'), findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('Full band')), findsOneWidget);
    expect(find.text('Second song private note'), findsNothing);
    await tester.tap(find.byTooltip('Hide my personal notes'));
    await tester.pumpAndSettle();
    expect(find.text('Next private note'), findsNothing);
    await tester.tap(find.text('Next song'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: current, matching: find.text('Full band')), findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('End of service')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short landscape stage keeps navigation available', (tester) async {
    await loadPage(tester, size: const Size(800, 450), load: (_) async => {});
    await tester.pumpAndSettle();
    expect(find.byTooltip('Performance options'), findsOneWidget);
    await tester.tap(find.byTooltip('Enter focus mode'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stage-current')), findsOneWidget);
    await tester.tap(find.text('Next cue'));
    await tester.pumpAndSettle();
    expect(find.text('Song 1/2  •  Cue 2/2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty and unavailable song occurrences are safe in stage view', (tester) async {
    await loadPage(tester, load: (_) async => {}, snapshot: [
      LiveSong(roadmapId: 'empty', title: 'Empty arrangement', cues: const []),
      LiveSong(roadmapId: 'missing', title: 'Missing arrangement', available: false, cues: const []),
      songs().first,
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enter focus mode'));
    await tester.pumpAndSettle();
    expect(find.text('No roadmap cues for this song.'), findsOneWidget);
    expect(find.text('Song 1/3  •  Cue 0/0'), findsOneWidget);
    await tester.tap(find.text('Next song'));
    await tester.pumpAndSettle();
    expect(find.text('Song 2/3  •  Cue 0/0'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('stage-current')),
      matching: find.text('Roadmap unavailable. Continue to the next song when ready.')), findsOneWidget);
    await tester.tap(find.text('Next song'));
    await tester.pumpAndSettle();
    expect(find.text('Song 3/3  •  Cue 1/2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stage clears notes and cues immediately on account invalidation', (tester) async {
    final changes = StreamController<bool>.broadcast();
    await loadPage(tester, sessionValid: changes.stream,
      load: (_) async => {'same-id': 'Private stage note'});
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enter focus mode'));
    await tester.pumpAndSettle();
    expect(find.text('Private stage note'), findsOneWidget);
    changes.add(false);
    await tester.pumpAndSettle();
    expect(find.text('Private stage note'), findsNothing);
    expect(find.byKey(const ValueKey('stage-current')), findsNothing);
    expect(find.text('Session ended'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await changes.close();
  });

  testWidgets('navigate cues, songs and text size on a phone', (tester) async {
    await loadPage(tester, load: (_) async => {});
    await tester.pumpAndSettle();
    expect(find.text('Piano only'), findsOneWidget);
    expect(find.text('Song 1/2  •  Cue 1/2'), findsOneWidget);
    await tester.tap(find.text('Next cue'));
    await tester.pumpAndSettle();
    expect(find.text('Song 1/2  •  Cue 2/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase cue text size'));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text('Build into chorus'));
    expect(text.style?.fontSize, 26);
    await tester.tap(find.text('Next song'));
    await tester.pumpAndSettle();
    expect(find.text('Full band'), findsOneWidget);
    expect(find.text('Piano only'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notes from a delayed previous song never attach to a new song', (tester) async {
    final first = Completer<Map<String, String>>();
    final second = Completer<Map<String, String>>();
    await loadPage(tester, load: (id) => id == 'a' ? first.future : second.future);
    await tester.tap(find.byTooltip('Go to next song'));
    await tester.pump(const Duration(milliseconds: 200));
    first.complete({'same-id': 'Previous song note'});
    await tester.pump();
    expect(find.text('Previous song note'), findsNothing);
    second.complete({'same-id': 'My second song note'});
    await tester.pumpAndSettle();
    expect(find.text('My second song note'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide my personal notes'));
    await tester.pumpAndSettle();
    expect(find.text('My second song note'), findsNothing);
    await tester.tap(find.byTooltip('Show my personal notes'));
    await tester.pumpAndSettle();
    expect(find.text('My second song note'), findsOneWidget);
  });

  testWidgets('desktop focus mode hides sidebar, shortcuts advance cues', (tester) async {
    await loadPage(tester, load: (_) async => {}, size: const Size(1280, 800));
    await tester.pumpAndSettle();
    expect(find.text('Sunday service'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('Song 1/2  •  Cue 2/2'), findsOneWidget);
    await tester.tap(find.byTooltip('Enter focus mode'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday service'), findsNothing);
    expect(find.byTooltip('Open song order'), findsOneWidget);
    await tester.tap(find.byTooltip('Exit focus mode'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday service'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rehearsal loop remains local and repeats current song', (tester) async {
    await loadPage(tester, load: (_) async => {}, size: const Size(1280, 900));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Enter rehearsal mode'));
    await tester.pumpAndSettle();
    expect(find.text('Rehearsal tools'), findsOneWidget);
    expect(find.text('Tap tempo'), findsNothing);
    expect(find.textContaining('BPM'), findsNothing);
    await tester.tap(find.text('Repeat song'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next cue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next cue'));
    await tester.pumpAndSettle();
    expect(find.text('Song 1/2  •  Cue 1/2'), findsOneWidget);
  });

  testWidgets('session end clears displayed cues and note content', (tester) async {
    final changes = StreamController<bool>.broadcast();
    await loadPage(tester,
      sessionValid: changes.stream,
      load: (_) async => {'same-id': 'Private cue'},
    );
    await tester.pumpAndSettle();
    expect(find.text('Private cue'), findsOneWidget);
    changes.add(false);
    await tester.pumpAndSettle();
    expect(find.text('Session ended'), findsOneWidget);
    expect(find.text('Private cue'), findsNothing);
    expect(find.text('Piano only'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await changes.close();
  });
}
