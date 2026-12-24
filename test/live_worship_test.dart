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
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: LiveWorshipPage(
      serviceName: 'Sunday service',
      songs: songs(),
      abbreviations: const {'Intro': 'I', 'Turnaround': 'Ta', 'Refrain': 'Rf'},
      loadNotes: load,
      sessionValid: sessionValid,
    ),
  ));
  await tester.pump();
}

void main() {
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
