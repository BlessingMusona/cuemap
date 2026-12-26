import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/live_session.dart';

LiveSong song(String id, {int cues = 3}) => LiveSong(
  roadmapId: id,
  title: 'Song $id',
  cues: [
    for (var i = 0; i < cues; i++) LiveCue(
      type: 'Cue ${i + 1}',
      instructions: 'Instruction ${i + 1}',
      sectionId: '$id-$i',
    ),
  ],
);

void main() {
  test('stage preview is read only and counts ordered positions', () {
    final a = song('a', cues: 2);
    final session = LiveSession([a, song('empty', cues: 0), a]);
    expect(session.positionCount, 5);
    expect(session.positionNumber, 1);
    expect(session.positionFraction, 0.2);
    expect(session.previewNext()?.cueIndex, 1);
    expect(session.sectionIndex, 0);
    session.advance();
    expect(session.positionNumber, 2);
    final empty = session.previewNext()!;
    expect(empty.songIndex, 1);
    expect(empty.cueIndex, -1);
    expect(empty.cue, isNull);
    final repeat = session.previewNext(repeat: true)!;
    expect(repeat.songIndex, 0);
    expect(repeat.cueIndex, 0);
    expect(repeat.repeatsSong, isTrue);
    session.advance();
    expect(session.positionNumber, 3);
    expect(session.previewNext()?.songIndex, 2);
    expect(session.previewNext()?.song, same(a));
    session.goToPosition(2, 1);
    expect(session.positionNumber, 5);
    expect(session.positionFraction, 1.0);
    expect(session.previewNext(), isNull);
    expect(LiveSession([]).positionFraction, 0.0);
    expect(LiveSession([]).currentStep, isNull);
  });

  test('advance and retreat across song boundaries without wrapping service', () {
    final session = LiveSession([song('a', cues: 2), song('b', cues: 1)]);
    expect(session.songIndex, 0);
    expect(session.sectionIndex, 0);
    expect(session.canRetreat(), isFalse);
    expect(session.advance(), isTrue);
    expect(session.sectionIndex, 1);
    expect(session.nextCueLabel(), 'Song b');
    expect(session.advance(), isTrue);
    expect(session.songIndex, 1);
    expect(session.sectionIndex, 0);
    expect(session.canAdvance(), isFalse);
    expect(session.advance(), isFalse);
    expect(session.retreat(), isTrue);
    expect(session.songIndex, 0);
    expect(session.sectionIndex, 1);
  });

  test('repeated roadmap IDs remain separate occurrences', () {
    final a = song('a');
    final session = LiveSession([a, song('b'), a]);
    expect(session.goToSong(2), isTrue);
    expect(session.current, same(a));
    expect(session.songIndex, 2);
    expect(session.previousSong(), isTrue);
    expect(session.current?.roadmapId, 'b');
    expect(session.nextSong(), isTrue);
    expect(session.songIndex, 2);
    expect(session.sectionIndex, 0);
  });

  test('repeat mode stays within current song and wraps cue selection', () {
    final session = LiveSession([song('a', cues: 2), song('b')]);
    expect(session.retreat(repeat: true), isTrue);
    expect(session.sectionIndex, 1);
    expect(session.nextCueLabel(repeat: true), 'Repeat • Cue 1');
    expect(session.advance(repeat: true), isTrue);
    expect(session.songIndex, 0);
    expect(session.sectionIndex, 0);
    expect(session.advance(repeat: true), isTrue);
    expect(session.restartSong(), isTrue);
    expect(session.sectionIndex, 0);
  });

  test('empty and missing arrangements permit song navigation safely', () {
    final empty = LiveSession([]);
    expect(empty.current, isNull);
    expect(empty.cue, isNull);
    expect(empty.advance(), isFalse);
    expect(empty.nextSong(), isFalse);
    final session = LiveSession([song('empty', cues: 0), song('b', cues: 1)]);
    expect(session.sectionIndex, -1);
    expect(session.cue, isNull);
    expect(session.canAdvance(repeat: true), isFalse);
    expect(session.advance(), isTrue);
    expect(session.songIndex, 1);
    expect(session.retreat(), isTrue);
    expect(session.sectionIndex, -1);
  });

  test('roadmap snapshot defensively copies original cues', () {
    final sections = [
      {'section_id': 'a', 'type': 'Turnaround', 'cue': 'Piano only', 'bars': '4'},
    ];
    final raw = <String, dynamic>{'title': 'Song', 'key': 'C', 'tempo': '120', 'time': '4/4', 'sections': sections};
    final s = LiveSong.fromRoadmap('id', raw);
    sections.first['cue'] = 'Changed';
    sections.clear();
    expect(s.sections.single.instructions, 'Piano only');
    expect(s.sections.single.bars, '4');
    expect(s.metadata, 'Key C • 4/4');
  });
}
