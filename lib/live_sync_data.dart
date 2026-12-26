import 'live_session.dart';

/// A small, versioned pointer. The frozen song order is stored separately.
class LiveCursor {
  const LiveCursor({
    required this.sessionId, required this.controllerId, required this.active,
    required this.songIndex, required this.cueIndex, required this.revision,
  });

  factory LiveCursor.fromMap(Map row) => LiveCursor(
    sessionId: row['session_id'] as String,
    controllerId: row['controller_id'] as String?,
    active: row['active'] == true,
    songIndex: (row['song_index'] as num).toInt(),
    cueIndex: (row['cue_index'] as num).toInt(),
    revision: (row['revision'] as num).toInt(),
  );

  final String sessionId;
  final String? controllerId;
  final bool active;
  final int songIndex;
  final int cueIndex;
  final int revision;

  bool newerThan(LiveCursor previous) =>
      sessionId == previous.sessionId && revision > previous.revision;

  bool isValidFor(LiveSession session) => session.validPosition(songIndex, cueIndex);
}

class SharedLiveSnapshot {
  SharedLiveSnapshot.fromMap(Map row)
    : name = (row['service_name'] ?? 'Service').toString(),
      sessionId = row['session_id'] as String,
      songs = List<LiveSong>.unmodifiable(
        (row['songs'] as List).map((raw) {
          final song = raw as Map;
          return LiveSong.fromRoadmap(
            song['roadmap_id'] as String,
            song,
            available: song['available'] == true,
          );
        }),
      );

  final String name;
  final String sessionId;
  final List<LiveSong> songs;
}

class LiveSyncSpec {
  const LiveSyncSpec({
    required this.teamId, required this.serviceId, required this.userId,
    required this.initialCursor, required this.initialLeading,
  });
  final String teamId;
  final String serviceId;
  final String userId;
  final LiveCursor initialCursor;
  final bool initialLeading;
}
