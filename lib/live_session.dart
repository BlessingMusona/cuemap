/// Immutable snapshot of a single musical cue.
class LiveCue {
  const LiveCue({
    required this.type,
    required this.instructions,
    this.sectionId,
    this.bars = '',
  });

  factory LiveCue.fromMap(Map raw) => LiveCue(
    type: (raw['type'] ?? 'Section').toString(),
    instructions: (raw['cue'] ?? '').toString(),
    sectionId: raw['section_id']?.toString(),
    bars: (raw['bars'] ?? '').toString(),
  );

  final String type;
  final String instructions;
  final String? sectionId;
  final String bars;
}

/// One occurrence of a song in a service. The same roadmap may be repeated.
class LiveSong {
  LiveSong({
    required this.roadmapId,
    required this.title,
    required Iterable<LiveCue> cues,
    this.artist = '',
    this.key = '',
    this.time = '',
    this.available = true,
  }) : sections = List<LiveCue>.unmodifiable(cues);

  factory LiveSong.fromRoadmap(String id, Map raw, {bool available = true}) {
    final title = (raw['title'] ?? '').toString().trim();
    final sections = raw['sections'];
    return LiveSong(
      roadmapId: id,
      title: title.isEmpty ? 'Untitled song' : title,
      artist: (raw['artist'] ?? '').toString(),
      key: (raw['key'] ?? '').toString(),
      time: (raw['time'] ?? '').toString(),
      cues: sections is List
          ? sections.whereType<Map>().map(LiveCue.fromMap).toList()
          : const [],
      available: available,
    );
  }

  final String roadmapId;
  final String title;
  final String artist;
  final String key;
  final String time;
  final bool available;
  final List<LiveCue> sections;

  String get metadata => [
    if (key.isNotEmpty) 'Key $key',
    if (time.isNotEmpty) time,
  ].join(' • ');
}

/// A read-only position used to preview the next manual performance step.
/// Song occurrences are identified by index, not roadmap ID.
class LiveStep {
  const LiveStep({required this.songIndex, required this.cueIndex,
    required this.song, this.repeatsSong = false});

  final int songIndex;
  final int cueIndex;
  final LiveSong song;
  final bool repeatsSong;
  LiveCue? get cue => cueIndex < 0 ? null : song.sections[cueIndex];
}

/// Local navigation state only; it never mutates the underlying service data.
class LiveSession {
  LiveSession(Iterable<LiveSong> songs)
      : songs = List<LiveSong>.unmodifiable(songs) {
    _sectionIndex = current?.sections.isNotEmpty == true ? 0 : -1;
  }

  final List<LiveSong> songs;
  int _songIndex = 0;
  late int _sectionIndex;
  int get songIndex => _songIndex;
  int get sectionIndex => _sectionIndex;
  LiveSong? get current => songs.isEmpty ? null : songs[_songIndex];
  LiveSong? get upcoming => _songIndex + 1 < songs.length ? songs[_songIndex + 1] : null;
  LiveCue? get cue => _sectionIndex < 0 ? null : current?.sections[_sectionIndex];
  bool get hasPreviousSong => songs.isNotEmpty && _songIndex > 0;
  bool get hasNextSong => upcoming != null;

  int _stepsFor(LiveSong song) => song.sections.isEmpty ? 1 : song.sections.length;

  /// A position through the saved sequence, not a count of performed cues.
  /// An empty/unavailable song still occupies one step in the sequence.
  int get positionCount => songs.fold(0, (total, song) => total + _stepsFor(song));
  int get positionNumber {
    if (songs.isEmpty) return 0;
    var previous = 0;
    for (var i = 0; i < _songIndex; i++) {
      previous += _stepsFor(songs[i]);
    }
    return previous + (_sectionIndex < 0 ? 1 : _sectionIndex + 1);
  }

  double get positionFraction => positionCount == 0 ? 0.0 : positionNumber / positionCount;

  LiveStep? get currentStep {
    final song = current;
    if (song == null) return null;
    return LiveStep(songIndex: _songIndex, cueIndex: _sectionIndex, song: song);
  }

  /// Simulates the next action without advancing or publishing the cursor.
  LiveStep? previewNext({bool repeat = false}) {
    final song = current;
    if (song == null || !canAdvance(repeat: repeat)) return null;
    if (_sectionIndex + 1 < song.sections.length) {
      return LiveStep(songIndex: _songIndex, cueIndex: _sectionIndex + 1, song: song);
    }
    if (repeat) {
      return LiveStep(songIndex: _songIndex, cueIndex: 0, song: song, repeatsSong: true);
    }
    final next = upcoming!;
    return LiveStep(songIndex: _songIndex + 1,
      cueIndex: next.sections.isEmpty ? -1 : 0, song: next);
  }

  bool canAdvance({bool repeat = false}) {
    final s = current;
    if (s == null) return false;
    if (repeat) return s.sections.length > 1;
    return _sectionIndex + 1 < s.sections.length || hasNextSong;
  }

  bool canRetreat({bool repeat = false}) {
    final s = current;
    if (s == null) return false;
    if (repeat) return s.sections.length > 1;
    return _sectionIndex > 0 || hasPreviousSong;
  }

  bool goToSong(int index, {bool lastCue = false}) {
    if (index < 0 || index >= songs.length) return false;
    final section = songs[index].sections.isEmpty
        ? -1
        : lastCue ? songs[index].sections.length - 1 : 0;
    if (_songIndex == index && _sectionIndex == section) return false;
    _songIndex = index;
    _sectionIndex = section;
    return true;
  }

  /// Apply an exact position from a remote session, including empty songs.
  bool goToPosition(int songIndex, int cueIndex) {
    if (!validPosition(songIndex, cueIndex)) return false;
    if (_songIndex == songIndex && _sectionIndex == cueIndex) return false;
    _songIndex = songIndex;
    _sectionIndex = cueIndex;
    return true;
  }

  bool validPosition(int songIndex, int cueIndex) {
    if (songIndex < 0 || songIndex >= songs.length) return false;
    final count = songs[songIndex].sections.length;
    return count == 0 ? cueIndex == -1 : cueIndex >= 0 && cueIndex < count;
  }

  bool previousSong() => hasPreviousSong && goToSong(_songIndex - 1);
  bool nextSong() => hasNextSong && goToSong(_songIndex + 1);
  bool restartSong() => goToSong(_songIndex);

  bool selectCue(int index) {
    final s = current;
    if (s == null || index < 0 || index >= s.sections.length || index == _sectionIndex) return false;
    _sectionIndex = index;
    return true;
  }

  bool advance({bool repeat = false}) {
    final s = current;
    if (!canAdvance(repeat: repeat) || s == null) return false;
    if (_sectionIndex + 1 < s.sections.length) {
      return selectCue(_sectionIndex + 1);
    }
    return repeat ? selectCue(0) : nextSong();
  }

  bool retreat({bool repeat = false}) {
    final s = current;
    if (!canRetreat(repeat: repeat) || s == null) return false;
    if (_sectionIndex > 0) return selectCue(_sectionIndex - 1);
    if (repeat) return selectCue(s.sections.length - 1);
    return goToSong(_songIndex - 1, lastCue: true);
  }

  /// Next manual step description, including cross-song transitions.
  String nextCueLabel({bool repeat = false}) {
    final s = current;
    if (s == null) return 'No songs';
    if (_sectionIndex + 1 < s.sections.length) return s.sections[_sectionIndex + 1].type;
    if (repeat && s.sections.length > 1) return 'Repeat • ${s.sections.first.type}';
    if (repeat) return 'Repeat song';
    return upcoming?.title ?? 'End of service';
  }
}
