import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/live_session.dart';
import 'package:cuemap/live_sync_data.dart';

LiveCursor cursor({String session = 'session-a', int revision = 1, int song = 0,
  int cue = 0, bool active = true, String? leader = 'leader-a'}) =>
  LiveCursor.fromMap({
    'session_id': session, 'revision': revision, 'song_index': song,
    'cue_index': cue, 'active': active, 'controller_id': leader,
  });

void main() {
  final raw = {
    'session_id': 'session-a',
    'service_name': 'Sunday worship',
    'songs': [
      {'roadmap_id': 'a', 'title': 'Song A', 'available': true,
        'sections': [
          {'type': 'V1', 'cue': 'Keys only', 'section_id': 'v1'},
          {'type': 'Ch', 'cue': 'Full band', 'section_id': 'ch'},
        ]},
      {'roadmap_id': 'missing', 'available': false, 'sections': []},
      {'roadmap_id': 'a', 'title': 'Song A', 'available': true,
        'sections': [{'type': 'Rf', 'cue': 'Quiet', 'section_id': 'rf'}]},
    ],
  };

  test('snapshot preserves repeated occurrences, order and unavailable song', () {
    final snapshot = SharedLiveSnapshot.fromMap(raw);
    expect(snapshot.name, 'Sunday worship');
    expect(snapshot.songs.map((s) => s.roadmapId), ['a', 'missing', 'a']);
    expect(snapshot.songs[1].available, isFalse);
    expect(snapshot.songs[0].sections[1].instructions, 'Full band');
    expect(snapshot.songs[2].sections.first.type, 'Rf');
    expect(() => snapshot.songs.clear(), throwsUnsupportedError);
  });

  test('exact shared positions are applied atomically, including repeated songs', () {
    final session = LiveSession(SharedLiveSnapshot.fromMap(raw).songs);
    expect(cursor(song: 0, cue: 1).isValidFor(session), isTrue);
    expect(session.goToPosition(0, 1), isTrue);
    expect(session.cue?.type, 'Ch');
    expect(session.goToPosition(1, -1), isTrue);
    expect(session.cue, isNull);
    expect(session.goToPosition(2, 0), isTrue);
    expect(session.songIndex, 2);
    expect(session.cue?.type, 'Rf');
    expect(session.goToPosition(2, 0), isFalse);
  });

  test('malformed remote cursor cannot corrupt current position', () {
    final session = LiveSession(SharedLiveSnapshot.fromMap(raw).songs);
    for (final c in [
      cursor(song: -1), cursor(song: 3), cursor(song: 1, cue: 0),
      cursor(song: 0, cue: -1), cursor(song: 0, cue: 2),
    ]) {
      expect(c.isValidFor(session), isFalse);
      expect(session.goToPosition(c.songIndex, c.cueIndex), isFalse);
      expect(session.songIndex, 0);
      expect(session.sectionIndex, 0);
    }
  });

  test('revision comparisons are scoped to a single session', () {
    final old = cursor(revision: 7);
    expect(cursor(revision: 8).newerThan(old), isTrue);
    expect(cursor(revision: 7).newerThan(old), isFalse);
    expect(cursor(revision: 6).newerThan(old), isFalse);
    expect(cursor(session: 'session-b', revision: 100).newerThan(old), isFalse);
    expect(cursor(revision: 8, active: false).active, isFalse);
    expect(cursor(leader: null).controllerId, isNull);
  });
}
