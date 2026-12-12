import 'dart:convert';
import 'dart:math';

import 'personal_notes.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_gate.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

const defaults = {
  'Intro': 'I',
  'Verse': 'V',
  'Verse 1': 'V1',
  'Verse 2': 'V2',
  'Verse 3': 'V3',
  'Verse 4': 'V4',
  'Pre-Chorus': 'PC',
  'Chorus': 'C',
  'Bridge': 'B',
  'Bridge 1': 'B1',
  'Bridge 2': 'B2',
  'Refrain': 'Rf',
  'Turnaround': 'Ta',
  'Vamp': 'Vp',
  'Instrumental': 'Inst',
  'Interlude': 'Int',
  'Solo': 'S',
  'Breakdown': 'Bd',
  'Tag': 'Tg',
  'Outro': 'O',
  'Ending': 'E',
};
const cues = [
  'Hits',
  'Piano in',
  'Drums out',
  'Full groove',
  'Build',
  'Dynamics down',
  'Piano only',
  'Softly',
  'Bass in',
  'Four on the floor',
  'Closed Hi-Hat groove',
];
String newSectionId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

void ensureSectionIds(Map song) {
  final seen = <String>{};
  for (final s in song['sections']) {
    final id = s['section_id'];
    if (id is! String ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        ).hasMatch(id) ||
        !seen.add(id)) {
      s['section_id'] = newSectionId();
      seen.add(s['section_id'] as String);
    }
  }
}

Map<String, dynamic> newSong() => {
  'title': 'Untitled song',
  'artist': '',
  'key': 'C',
  'tempo': '120',
  'time': '4/4',
  'writers': '',
  'sections': <dynamic>[],
};
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await Supabase.initialize(
    url: const String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: 'https://cxpeyahdupwucgepgqvs.supabase.co',
    ),
    anonKey: const String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
      defaultValue: 'sb_publishable_IPS3eMb7e6JKlyuk9YkaKA_rGSgJfFG',
    ),
  );
  runApp(
    AccountGate(
      workspace: (id, back) => CueMap(prefs, userId: id, onBack: back),
    ),
  );
}

class CueMap extends StatefulWidget {
  final SharedPreferences prefs;
  final String userId;
  final VoidCallback? onBack;
  final Map<String, dynamic>? sharedSong;
  final bool sharedEditable;
  final String? roadmapId;
  final Future<void> Function(Map<String, dynamic>)? onSharedSave;
  const CueMap(
    this.prefs, {
    super.key,
    this.userId = "local",
    this.onBack,
    this.sharedSong,
    this.sharedEditable = false,
    this.onSharedSave,
    this.roadmapId,
  });
  @override
  State<CueMap> createState() => _CueMapState();
}

class _CueMapState extends State<CueMap> {
  final navKey = GlobalKey<NavigatorState>();
  late List<dynamic> songs;
  late Map<String, String> abbreviations;
  late List<dynamic> sets;
  late String theme;
  bool sequence = false;
  bool sharedBusy = false;
  int page = 0;
  int selected = 0;
  int setIndex = 0;
  String search = '';
  @override
  void initState() {
    super.initState();
    songs = jsonDecode(
      widget.prefs.getString('${widget.userId}:songs') ?? '[]',
    );
    sets = jsonDecode(widget.prefs.getString('${widget.userId}:sets') ?? '[]');
    abbreviations = Map<String, String>.from(
      jsonDecode(
        widget.prefs.getString('${widget.userId}:abbreviations') ??
            jsonEncode(defaults),
      ),
    );
    theme = widget.prefs.getString('${widget.userId}:theme') ?? 'System';
    if (widget.sharedSong != null) {
      songs = [jsonDecode(jsonEncode(widget.sharedSong))];
      page = 2;
      sequence = true;
    }
  }

  void save() {
    if (widget.sharedSong != null) return;
    widget.prefs.setString('${widget.userId}:songs', jsonEncode(songs));
    widget.prefs.setString('${widget.userId}:sets', jsonEncode(sets));
    widget.prefs.setString(
      '${widget.userId}:abbreviations',
      jsonEncode(abbreviations),
    );
    widget.prefs.setString('${widget.userId}:theme', theme);
  }

  void change(VoidCallback f) {
    setState(f);
    save();
  }

  void addSong() {
    change(() {
      songs.add(newSong());
      selected = songs.length - 1;
      page = 2;
      sequence = false;
    });
  }

  String label(String type) => abbreviations[type] ?? type;
  Future<String?> ask(String title, String value) async {
    var v = value;
    return showDialog<String>(
      context: (navKey.currentContext ?? context),
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: value,
          autofocus: true,
          onChanged: (s) => v = s,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, v.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> addSection(Map song) async {
    final draft = (song['sections'] as List)
        .map((s) => Map<String, dynamic>.from(s as Map))
        .toList();
    final labels = Map<String, String>.from(abbreviations);
    final ok = await showDialog<bool>(
      context: (navKey.currentContext ?? context),
      builder: (ctx) => _SequenceDialog(draft: draft, labels: labels),
    );
    if (ok == true)
      change(() {
        song['sections'] = draft;
        abbreviations = labels;
      });
  }

  Future<void> editSection(Map section) async {
    String cue = section['cue'] ?? '', bars = section['bars'] ?? '';
    final ok = await showDialog<bool>(
      context: (navKey.currentContext ?? context),
      builder: (ctx) => AlertDialog(
        title: Text(section['type']),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: cue,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Musical instructions',
                ),
                onChanged: (v) => cue = v,
              ),
              DropdownButtonFormField<String>(
                hint: const Text('Add preset cue'),
                items: cues
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    cue = cue.isEmpty ? v : '$cue\n$v';
                    Navigator.pop(ctx, true);
                  }
                },
              ),
              TextFormField(
                initialValue: bars,
                decoration: const InputDecoration(labelText: 'Bars (optional)'),
                onChanged: (v) => bars = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true)
      change(() {
        section['cue'] = cue;
        section['bars'] = bars;
      });
  }

  Future<List<int>> unused() async => [];
  Future<void> export(Map song, {Map<String, String> notes = const {}}) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(36),
        header: (c) => pw.Column(
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  '${song['title']}',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text('Page: ${c.pageNumber}/${c.pagesCount}'),
              ],
            ),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('${song['artist']}'),
                pw.Text(
                  'Key: ${song['key']}    Tempo: ${song['tempo']}    Time: ${song['time']}',
                ),
              ],
            ),
            pw.SizedBox(height: 12),
          ],
        ),
        footer: (c) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Writers: ${song['writers']}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        build: (c) => [
          for (final s in song['sections'])
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Container(
                    width: 29,
                    height: 29,
                    alignment: pw.Alignment.center,
                    decoration: pw.BoxDecoration(
                      shape: pw.BoxShape.circle,
                      border: pw.Border.all(),
                    ),
                    child: pw.Text(
                      label(s['type']),
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  ),
                  pw.SizedBox(width: 7),
                  if ('${s['cue']}${s['bars'] ?? ''}'.isNotEmpty ||
                      notes.containsKey(s['section_id']))
                    pw.Expanded(
                      child: pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(),
                          borderRadius: pw.BorderRadius.circular(8),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              '${s['cue']}${(s['bars'] ?? '').isEmpty ? '' : '  (${s['bars']} bars)'}',
                              style: const pw.TextStyle(fontSize: 10),
                            ),
                            if (notes.containsKey(s['section_id']))
                              pw.Text(
                                'Personal: ${notes[s['section_id']]}',
                                style: const pw.TextStyle(
                                  fontSize: 10,
                                  color: PdfColors.purple700,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: '${song['title']}.pdf',
    );
  }

  Widget field(Map song, String key, String name) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      key: ValueKey('$selected-$key'),
      initialValue: song[key],
      decoration: InputDecoration(
        labelText: name,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) {
        song[key] = v;
        save();
        setState(() {});
      },
    ),
  );
  Widget preview(Map song) => Card(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.black, fontSize: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              song['title'],
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            Text(song['artist']),
            Text(
              'Key: ${song['key']}   Tempo: ${song['tempo']}   Time: ${song['time']}',
            ),
            const Divider(),
            for (final s in song['sections'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(),
                      ),
                      child: Text(label(s['type'])),
                    ),
                    const SizedBox(width: 8),
                    if ('${s['cue']}${s['bars'] ?? ''}'.isNotEmpty)
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            border: Border.all(),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${s['cue']}${(s['bars'] ?? '').isEmpty ? '' : ' (${s['bars']} bars)'}',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Text('Writers: ${song['writers']}'),
          ],
        ),
      ),
    ),
  );
  Widget library() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      FilledButton.icon(
        onPressed: addSong,
        icon: const Icon(Icons.add),
        label: const Text('New song'),
      ),
      TextField(
        decoration: const InputDecoration(labelText: 'Search songs'),
        onChanged: (v) => setState(() => search = v),
      ),
      for (int i = 0; i < songs.length; i++)
        if ('${songs[i]['title']} ${songs[i]['artist']}'.toLowerCase().contains(
          search.toLowerCase(),
        ))
          ListTile(
            title: Text(songs[i]['title']),
            subtitle: Text(songs[i]['artist']),
            onTap: () => setState(() {
              selected = i;
              page = 2;
              sequence = false;
            }),
            trailing: PopupMenuButton<String>(
              icon: const Icon(Icons.settings_outlined),
              onSelected: (v) {
                if (v == 'Duplicate') {
                  change(() => songs.add(jsonDecode(jsonEncode(songs[i]))));
                } else {
                  change(() {
                    songs.removeAt(i);
                    for (final s in sets) {
                      s['songs'].removeWhere((n) => n == i);
                      s['songs'] = (s['songs'] as List)
                          .map((n) => n > i ? n - 1 : n)
                          .toList();
                    }
                    selected = 0;
                  });
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'Duplicate', child: Text('Duplicate')),
                PopupMenuItem(value: 'Delete', child: Text('Delete')),
              ],
            ),
          ),
    ],
  );
  Widget editor() {
    if (songs.isEmpty)
      return Center(
        child: FilledButton(
          onPressed: addSong,
          child: const Text('Create a song'),
        ),
      );
    final song = songs[selected] as Map;
    final sections = song['sections'] as List;
    if (!sequence)
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Song information',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  for (final e in {
                    'title': 'Song title',
                    'artist': 'Artist',
                    'key': 'Key',
                    'tempo': 'Tempo (BPM)',
                    'time': 'Time signature',
                    'writers': 'Songwriters',
                  }.entries)
                    field(song, e.key, e.value),
                  FilledButton.icon(
                    onPressed: () => setState(() => sequence = true),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(
                      sections.isEmpty ? 'Create Sequence' : 'Edit Sequence',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() => sequence = false),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Song information'),
              ),
              FilledButton.icon(
                onPressed: () => addSection(song),
                icon: const Icon(Icons.add),
                label: const Text('Edit Sequence'),
              ),
              OutlinedButton.icon(
                onPressed: () => export(song),
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Export PDF'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey('sequence-$selected'),
            padding: const EdgeInsets.all(12),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 650),
                  child: Card(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: DefaultTextStyle(
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 13,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song['title'],
                              style: const TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Wrap(
                              spacing: 20,
                              runSpacing: 4,
                              children: [
                                Text(song['artist']),
                                Text(
                                  'Key: ${song['key']}    Tempo: ${song['tempo']}    Time: ${song['time']}',
                                ),
                              ],
                            ),
                            const Divider(),
                            ReorderableListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              itemCount: sections.length,
                              onReorder: (a, b) => change(() {
                                if (b > a) b--;
                                sections.insert(b, sections.removeAt(a));
                              }),
                              itemBuilder: (ctx, i) {
                                final s = sections[i] as Map;
                                return Padding(
                                  key: ObjectKey(s),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () async {
                                          final type = await showDialog<String>(
                                            context:
                                                (navKey.currentContext ??
                                                context),
                                            builder: (ctx) => SimpleDialog(
                                              title: const Text(
                                                'Change section',
                                              ),
                                              children: abbreviations.entries
                                                  .map(
                                                    (e) => SimpleDialogOption(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                            ctx,
                                                            e.key,
                                                          ),
                                                      child: Text(
                                                        '${e.value} — ${e.key}',
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          );
                                          if (type != null)
                                            change(() => s['type'] = type);
                                        },
                                        child: Container(
                                          width: 34,
                                          height: 34,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(),
                                          ),
                                          child: Text(
                                            label(s['type']),
                                            style: const TextStyle(
                                              color: Colors.black,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextFormField(
                                          key: ValueKey(
                                            '${identityHashCode(s)}-${s['cueRevision'] ?? 0}',
                                          ),
                                          initialValue: s['cue'] ?? '',
                                          minLines: 1,
                                          maxLines: null,
                                          style: const TextStyle(
                                            color: Colors.black,
                                            fontSize: 13,
                                          ),
                                          cursorColor: Colors.black,
                                          decoration: InputDecoration(
                                            isDense: true,
                                            hintText: 'Add cue…',
                                            hintStyle: const TextStyle(
                                              color: Colors.black38,
                                              fontSize: 12,
                                            ),
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 8,
                                                ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              borderSide: BorderSide(
                                                color: (s['cue'] ?? '').isEmpty
                                                    ? Colors.black12
                                                    : Colors.black,
                                              ),
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              borderSide: const BorderSide(
                                                color: Color(0xff4169e1),
                                              ),
                                            ),
                                          ),
                                          onChanged: (v) {
                                            s['cue'] = v;
                                            save();
                                          },
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          color: Colors.black54,
                                          size: 20,
                                        ),
                                        onSelected: (v) async {
                                          if (v == 'duplicate') {
                                            change(
                                              () => sections.insert(i + 1, {
                                                ...Map<String, dynamic>.from(s),
                                                'section_id': newSectionId(),
                                              }),
                                            );
                                          } else if (v == 'delete') {
                                            change(() => sections.removeAt(i));
                                          } else if (v == 'bars') {
                                            final value = await ask(
                                              'Bars (optional)',
                                              s['bars'] ?? '',
                                            );
                                            if (value != null)
                                              change(() => s['bars'] = value);
                                          } else if (v.startsWith('cue:')) {
                                            final cue = v.substring(4);
                                            change(() {
                                              s['cue'] =
                                                  (s['cue'] ?? '').isEmpty
                                                  ? cue
                                                  : '${s['cue']}\n$cue';
                                              s['cueRevision'] =
                                                  (s['cueRevision'] ?? 0) + 1;
                                            });
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          const PopupMenuItem(
                                            value: 'duplicate',
                                            child: Text('Duplicate section'),
                                          ),
                                          PopupMenuItem(
                                            value: 'bars',
                                            child: Text(
                                              'Bars: ${(s['bars'] ?? '').isEmpty ? 'Not set' : s['bars']}',
                                            ),
                                          ),
                                          const PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Delete section'),
                                          ),
                                          const PopupMenuDivider(),
                                          for (final cue in cues)
                                            PopupMenuItem(
                                              value: 'cue:$cue',
                                              child: Text(cue),
                                            ),
                                        ],
                                      ),
                                      ReorderableDragStartListener(
                                        index: i,
                                        child: const Icon(
                                          Icons.drag_handle,
                                          color: Colors.black54,
                                          size: 20,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: TextButton.icon(
                                onPressed: () => addSection(song),
                                icon: const Icon(Icons.add),
                                label: const Text('Edit Sequence'),
                              ),
                            ),
                            if ('${song['writers']}'.isNotEmpty)
                              Text('Writers: ${song['writers']}'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget settings() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text('Appearance', style: TextStyle(fontSize: 22)),
      DropdownButton<String>(
        value: theme,
        items: [
          'System',
          'Light',
          'Dark',
        ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) => change(() => theme = v!),
      ),
      const Text('Section abbreviations', style: TextStyle(fontSize: 22)),
      for (final e in abbreviations.entries)
        ListTile(
          title: Text(e.key),
          subtitle: Text(e.value),
          trailing: const Icon(Icons.edit),
          onTap: () async {
            final v = await ask(e.key, e.value);
            if (v != null && v.isNotEmpty)
              change(() => abbreviations[e.key] = v);
          },
        ),
      OutlinedButton(
        onPressed: () async {
          final name = await ask('Section name', '');
          if (name == null || name.isEmpty) return;
          final ab = await ask('Abbreviation', '');
          if (ab != null && ab.isNotEmpty)
            change(() => abbreviations[name] = ab);
        },
        child: const Text('Add custom section'),
      ),
      TextButton(
        onPressed: () => change(
          () => abbreviations = {
            ...defaults,
            ...Map.fromEntries(
              abbreviations.entries.where((e) => !defaults.containsKey(e.key)),
            ),
          },
        ),
        child: const Text('Restore default abbreviations'),
      ),
    ],
  );
  Widget setlists() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      FilledButton(
        onPressed: () async {
          final n = await ask('Setlist name', '');
          if (n != null && n.isNotEmpty)
            change(() => sets.add({'name': n, 'songs': []}));
        },
        child: const Text('New setlist'),
      ),
      for (final s in sets)
        ExpansionTile(
          title: Text(s['name']),
          children: [
            for (final i in s['songs'])
              ListTile(
                title: Text(songs[i]['title']),
                onTap: () => setState(() {
                  selected = i;
                  page = 2;
                  sequence = false;
                }),
                trailing: IconButton(
                  onPressed: () => change(() => s['songs'].remove(i)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ),
            for (int i = 0; i < songs.length; i++)
              if (!s['songs'].contains(i))
                TextButton(
                  onPressed: () => change(() => s['songs'].add(i)),
                  child: Text('Add ${songs[i]['title']}'),
                ),
          ],
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    if (widget.sharedSong != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            widget.sharedEditable ? 'Shared roadmap' : 'Roadmap • View only',
          ),
          actions: [
            if (widget.sharedEditable)
              TextButton(
                onPressed: sharedBusy
                    ? null
                    : () async {
                        setState(() => sharedBusy = true);
                        try {
                          ensureSectionIds(songs.first as Map);
                          await widget.onSharedSave!(
                            Map<String, dynamic>.from(songs.first as Map),
                          );
                          if (mounted) Navigator.of(context).pop(true);
                        } catch (e) {
                          if (mounted)
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text('$e')));
                        } finally {
                          if (mounted) setState(() => sharedBusy = false);
                        }
                      },
                child: Text(sharedBusy ? 'Saving…' : 'Save to team'),
              ),
            if (widget.roadmapId != null)
              IconButton(
                tooltip: 'My personal notes',
                icon: const Icon(
                  Icons.sticky_note_2_outlined,
                  color: Colors.purple,
                ),
                onPressed: sharedBusy
                    ? null
                    : () {
                        final saved = Map<String, dynamic>.from(
                          jsonDecode(jsonEncode(widget.sharedSong)) as Map,
                        );
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PersonalNotes(
                              roadmapId: widget.roadmapId!,
                              song: saved,
                              onExport: (notes) => export(saved, notes: notes),
                            ),
                          ),
                        );
                      },
              ),
            IconButton(
              onPressed: () => export(songs.first),
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: 'Export PDF',
            ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: sharedBusy,
          child: widget.sharedEditable
              ? editor()
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [preview(songs.first)],
                ),
        ),
      );
    }
    final names = ['Home', 'Songs', 'Editor', 'Setlists', 'Live', 'Settings'];
    final icons = [
      Icons.home,
      Icons.library_music,
      Icons.edit,
      Icons.list,
      Icons.music_note,
      Icons.settings,
    ];
    return MaterialApp(
      navigatorKey: navKey,
      debugShowCheckedModeBanner: false,
      title: 'CueMap',
      theme: portalTheme(),
      darkTheme: portalTheme(Brightness.dark),
      themeMode: theme == 'Dark'
          ? ThemeMode.dark
          : theme == 'Light'
          ? ThemeMode.light
          : ThemeMode.system,
      home: Builder(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            title: Text('CueMap • ${names[page]}'),
            actions: [
              if (widget.onBack != null)
                TextButton(
                  onPressed: widget.onBack,
                  child: const Text('Teams'),
                ),
            ],
          ),
          drawer: Drawer(
            child: ListView(
              children: [
                const DrawerHeader(
                  child: Text('CueMap', style: TextStyle(fontSize: 32)),
                ),
                for (int i = 0; i < names.length; i++)
                  ListTile(
                    leading: Icon(icons[i]),
                    title: Text(names[i]),
                    selected: page == i,
                    onTap: () {
                      setState(() => page = i);
                      Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ),
          body: page == 0
              ? ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text(
                      'Your music. Your roadmap.',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text('${songs.length} songs • ${sets.length} setlists'),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: addSong,
                      child: const Text('Create roadmap'),
                    ),
                    OutlinedButton(
                      onPressed: () => setState(() => page = 1),
                      child: const Text('Open song library'),
                    ),
                  ],
                )
              : page == 1
              ? library()
              : page == 2
              ? editor()
              : page == 3
              ? setlists()
              : page == 4
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (int i = 0; i < songs.length; i++)
                      TextButton(
                        onPressed: () => setState(() => selected = i),
                        child: Text(songs[i]['title']),
                      ),
                    if (songs.isNotEmpty) preview(songs[selected]),
                  ],
                )
              : settings(),
        ),
      ),
    );
  }
}

class _SequenceDialog extends StatefulWidget {
  final List<Map<String, dynamic>> draft;
  final Map<String, String> labels;
  const _SequenceDialog({required this.draft, required this.labels});
  @override
  State<_SequenceDialog> createState() => _SequenceDialogState();
}

class _SequenceDialogState extends State<_SequenceDialog> {
  final leftScroll = ScrollController();
  final rightScroll = ScrollController();
  static const groups = [
    ['Verse', 'Verse 1', 'Verse 2', 'Verse 3', 'Verse 4'],
    ['Chorus', 'Chorus 1', 'Chorus 2'],
    ['Bridge', 'Bridge 1', 'Bridge 2', 'Bridge 3'],
    ['Intro', 'Intro 1', 'Intro 2', 'Outro', 'Ending'],
    [
      'Instrumental',
      'Instrumental 1',
      'Instrumental 2',
      'Interlude',
      'Interlude 1',
      'Interlude 2',
    ],
    ['Tag', 'Turnaround', 'Vamp', 'Refrain'],
    ['Pre-Chorus', 'Post-Chorus', 'Breakdown', 'Solo'],
  ];
  static const extra = {
    'Chorus 1': 'C1',
    'Chorus 2': 'C2',
    'Bridge 3': 'B3',
    'Intro 1': 'I1',
    'Intro 2': 'I2',
    'Instrumental 1': 'Inst1',
    'Instrumental 2': 'Inst2',
    'Interlude 1': 'Int1',
    'Interlude 2': 'Int2',
    'Post-Chorus': 'PoC',
  };
  @override
  void initState() {
    super.initState();
    for (final e in extra.entries) {
      widget.labels.putIfAbsent(e.key, () => e.value);
    }
  }

  @override
  void dispose() {
    leftScroll.dispose();
    rightScroll.dispose();
    super.dispose();
  }

  void append(String type, [int? index]) {
    setState(
      () => widget.draft.insert(index ?? widget.draft.length, {
        'type': type,
        'section_id': newSectionId(),
        'cue': '',
        'bars': '',
      }),
    );
  }

  Future<void> custom() async {
    String name = '', abbr = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add new label'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Section name'),
              onChanged: (v) => name = v.trim(),
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Abbreviation'),
              onChanged: (v) => abbr = v.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || name.isEmpty || abbr.isEmpty) return;
    if (widget.labels.containsKey(name)) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('Label already exists')));
      return;
    }
    setState(() => widget.labels[name] = abbr);
  }

  Widget chip(String type) {
    final text = '${widget.labels[type] ?? type} · $type';
    return Draggable<String>(
      data: type,
      feedback: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(6),
        child: Padding(padding: const EdgeInsets.all(8), child: Text(text)),
      ),
      child: ActionChip(
        avatar: const Icon(Icons.drag_indicator, size: 15),
        label: Text(text),
        onPressed: () => append(type),
      ),
    );
  }

  Widget target(int index, Widget child) => DragTarget<String>(
    onAcceptWithDetails: (d) => append(d.data, index),
    builder: (ctx, candidates, rejected) => Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: candidates.isEmpty
                ? Colors.transparent
                : Theme.of(ctx).colorScheme.primary,
            width: 2,
          ),
        ),
      ),
      child: child,
    ),
  );
  Widget current() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Sequence (${widget.draft.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            children: [
              Expanded(
                child: Scrollbar(
                  controller: leftScroll,
                  child: ReorderableListView.builder(
                    scrollController: leftScroll,
                    buildDefaultDragHandles: false,
                    itemCount: widget.draft.length,
                    onReorder: (a, b) => setState(() {
                      if (b > a) b--;
                      widget.draft.insert(b, widget.draft.removeAt(a));
                    }),
                    itemBuilder: (ctx, i) {
                      final s = widget.draft[i];
                      return Column(
                        key: ObjectKey(s),
                        children: [
                          target(
                            i,
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              leading: ReorderableDragStartListener(
                                index: i,
                                child: const Icon(Icons.drag_indicator),
                              ),
                              title: Text('${s['type']}'),
                              subtitle: (s['cue'] ?? '').toString().isEmpty
                                  ? null
                                  : Text(
                                      s['cue'].toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              trailing: PopupMenuButton<String>(
                                icon: const Icon(Icons.edit_outlined),
                                onSelected: (v) => setState(() {
                                  if (v == 'duplicate') {
                                    widget.draft.insert(i + 1, {
                                      ...Map<String, dynamic>.from(s),
                                      'section_id': newSectionId(),
                                    });
                                  } else {
                                    widget.draft.removeAt(i);
                                  }
                                }),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'duplicate',
                                    child: Text('Duplicate'),
                                  ),
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Remove'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                      );
                    },
                  ),
                ),
              ),
              target(
                widget.draft.length,
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    widget.draft.isEmpty
                        ? 'Drop sections here or tap a label'
                        : 'Drop here to append',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
  Widget palette() {
    final grouped = groups.expand((g) => g).toSet();
    final customLabels = widget.labels.keys.where((k) => !grouped.contains(k));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Available sections',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Scrollbar(
              controller: rightScroll,
              child: ListView(
                controller: rightScroll,
                padding: const EdgeInsets.all(10),
                children: [
                  for (final g in groups) ...[
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: [
                        for (final t in g)
                          if (widget.labels.containsKey(t)) chip(t),
                      ],
                    ),
                    const Divider(),
                  ],
                  if (customLabels.isNotEmpty)
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: customLabels.map(chip).toList(),
                    ),
                  TextButton.icon(
                    onPressed: custom,
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Add new label'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 650;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: 850,
        height: size.height * 0.88,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Edit Sequence',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Tap a label to append it, or drag it into the sequence.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: narrow
                    ? Column(
                        children: [
                          Expanded(child: current()),
                          const SizedBox(height: 12),
                          Expanded(child: palette()),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: current()),
                          const SizedBox(width: 12),
                          Expanded(child: palette()),
                        ],
                      ),
              ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Save Sequence'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
