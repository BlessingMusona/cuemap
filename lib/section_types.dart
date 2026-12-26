/// Keep the persisted section type as a string (e.g. "Verse 5"). Existing
/// roadmaps, cue IDs, notes, PDFs and live sessions need no migration.
const sectionFamilies = <String, String>{
  'Intro': 'I',
  'Verse': 'V',
  'Pre-Chorus': 'PC',
  'Chorus': 'C',
  'Post-Chorus': 'PoC',
  'Bridge': 'B',
  'Refrain': 'Rf',
  'Turnaround': 'Ta',
  'Instrumental': 'Inst',
  'Interlude': 'Int',
  'Solo': 'S',
  'Breakdown': 'Bd',
  'Vamp': 'Vp',
  'Tag': 'Tg',
  'Outro': 'O',
  'Ending': 'E',
};

const numberedSectionFamilies = <String, int>{
  'Verse': 4,
  'Chorus': 2,
  'Bridge': 3,
  'Intro': 2,
  'Pre-Chorus': 2,
  'Post-Chorus': 2,
  'Refrain': 2,
  'Instrumental': 2,
  'Interlude': 2,
  'Ending': 2,
  'Outro': 2,
  'Tag': 2,
  'Turnaround': 2,
  'Vamp': 2,
  'Solo': 2,
  'Breakdown': 2,
};

String numberedSection(String family, int number) => '$family $number';

/// Recognizes only built-in families, leaving unrelated custom labels alone.
String? sectionFamily(String type) {
  if (sectionFamilies.containsKey(type)) return type;
  final match = RegExp(r'^(.+) ([1-9][0-9]*)$').firstMatch(type);
  final family = match?.group(1);
  return numberedSectionFamilies.containsKey(family) ? family : null;
}

String sectionAbbreviation(String type, Map<String, String> labels) {
  final explicit = labels[type]?.trim();
  if (explicit != null && explicit.isNotEmpty) return explicit;
  final family = sectionFamily(type);
  if (family == null) return type;
  final base = labels[family]?.trim();
  return '${base == null || base.isEmpty ? sectionFamilies[family] : base}${type.substring(family.length).trim()}';
}

/// Optional roadmap-owned custom labels. Ignore malformed legacy values.
Map<String, String> roadmapSectionLabels(Map song) {
  final raw = song['section_labels'];
  final result = <String, String>{};
  if (raw is Map) {
    for (final entry in raw.entries) {
      if (entry.key is String && entry.value is String) {
        result[entry.key as String] = entry.value as String;
      }
    }
  }
  return result;
}
