/// Date-only helpers: service dates belong to a calendar day, not UTC instants.
DateTime calendarDay(DateTime value) => DateTime(value.year, value.month, value.day);

DateTime? parseServiceDate(Object? value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:$|T)').firstMatch('$value');
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day ? date : null;
}

String serviceDateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

DateTime addCalendarDays(DateTime value, int days) =>
    DateTime(value.year, value.month, value.day + days);

DateTime monthStart(DateTime value, [int offset = 0]) =>
    DateTime(value.year, value.month + offset);

/// A Sunday-first calendar contains six full weeks, including adjacent dates.
List<DateTime> calendarCells(DateTime month) {
  final first = monthStart(month);
  final firstCell = addCalendarDays(first, -(first.weekday % 7));
  return List.generate(42, (index) => addCalendarDays(firstCell, index));
}

enum ServiceScope { upcoming, past, all }

List<String> serviceSongIds(Map row) =>
    ((row['song_ids'] as List?) ?? const []).map((id) => id.toString()).toList();

bool serviceInScope(Map row, ServiceScope scope, DateTime today) {
  if (scope == ServiceScope.all) return true;
  final date = parseServiceDate(row['service_date']);
  if (date == null) return false;
  final isPast = date.isBefore(calendarDay(today));
  return scope == ServiceScope.past ? isPast : !isPast;
}

List<Map<String, dynamic>> filterServices(
  Iterable<Map<String, dynamic>> rows, {
  required String query,
  required ServiceScope scope,
  required DateTime today,
}) {
  final needle = query.trim().toLowerCase();
  final result = rows.where((row) {
    return serviceInScope(row, scope, today) &&
        '${row['name'] ?? ''} ${row['service_date'] ?? ''}'
            .toLowerCase().contains(needle);
  }).toList();
  result.sort((a, b) {
    final x = parseServiceDate(a['service_date']);
    final y = parseServiceDate(b['service_date']);
    if (x == null) return y == null ? 0 : 1;
    if (y == null) return -1;
    final order = scope == ServiceScope.past ? y.compareTo(x) : x.compareTo(y);
    if (order != 0) return order;
    return '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase());
  });
  return result;
}

class ServicePlan {
  ServicePlan({
    required String name,
    required DateTime date,
    required Iterable<String> songIds,
  }) : name = name.trim(), date = calendarDay(date),
       songIds = List<String>.unmodifiable(songIds);

  factory ServicePlan.fromRow(Map row, {required DateTime fallbackDate}) =>
      ServicePlan(
        name: (row['name'] ?? '').toString(),
        date: parseServiceDate(row['service_date']) ?? fallbackDate,
        songIds: serviceSongIds(row),
      );

  final String name;
  final DateTime date;
  final List<String> songIds;

  Map<String, dynamic> toValues() => {
    'name': name,
    'service_date': serviceDateKey(date),
    'song_ids': List<String>.of(songIds),
  };

  bool sameAs(ServicePlan other) {
    if (name != other.name || date != other.date || songIds.length != other.songIds.length) {
      return false;
    }
    for (var i = 0; i < songIds.length; i++) {
      if (songIds[i] != other.songIds[i]) return false;
    }
    return true;
  }

  ServicePlan duplicate() => ServicePlan(
    name: name.isEmpty ? 'New service' : '$name (copy)',
    date: addCalendarDays(date, 7),
    songIds: songIds,
  );
}

/// UI identity belongs to an occurrence, not a song ID. A song can appear
/// more than once without creating duplicate widget keys during reordering.
class ServiceSongEntry {
  const ServiceSongEntry(this.token, this.roadmapId);
  final int token;
  final String roadmapId;
}

class ServiceQueue {
  ServiceQueue(Iterable<String> ids) { append(ids); }
  int _next = 0;
  final List<ServiceSongEntry> _entries = [];
  List<ServiceSongEntry> get entries => List.unmodifiable(_entries);
  List<String> get ids => _entries.map((entry) => entry.roadmapId).toList();

  void append(Iterable<String> ids) {
    for (final id in ids) {
      _entries.add(ServiceSongEntry(_next++, id));
    }
  }

  void remove(int token) => _entries.removeWhere((entry) => entry.token == token);

  /// Flutter's onReorder reports the insertion index before removal.
  void reorder(int from, int to) {
    if (from < 0 || from >= _entries.length || to < 0 || to > _entries.length) return;
    if (to > from) to--;
    if (to == from) return;
    _entries.insert(to, _entries.removeAt(from));
  }
}

Map<String, dynamic> roadmapData(Map<String, dynamic> row) {
  final raw = row['data'];
  return raw is Map
      ? Map<String, dynamic>.from(raw)
      : <String, dynamic>{'title': 'Unavailable song', 'sections': []};
}

String songTitle(Map song) {
  final title = (song['title'] ?? '').toString().trim();
  return title.isEmpty ? 'Untitled song' : title;
}

String songMetadata(Map song) {
  final values = <String>[
    if ((song['artist'] ?? '').toString().trim().isNotEmpty) '${song['artist']}',
    if ((song['key'] ?? '').toString().trim().isNotEmpty) 'Key ${song['key']}',
    if ((song['tempo'] ?? '').toString().trim().isNotEmpty) '${song['tempo']} BPM',
    if ((song['time'] ?? '').toString().trim().isNotEmpty) '${song['time']}',
  ];
  return values.join(' • ');
}

bool matchesSong(Map song, String query) {
  final needle = query.trim().toLowerCase();
  return '${songTitle(song)} ${songMetadata(song)}'.toLowerCase().contains(needle);
}
