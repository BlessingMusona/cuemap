import 'owner_telemetry.dart';
import 'dart:convert';
import 'dart:math';

import 'cloud_autosave.dart';
import 'section_types.dart';
import 'section_palette.dart';

import 'personal_notes.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_gate.dart';
import 'cuemap_design.dart';
import 'app_brand.dart';

import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'package:flutter/services.dart';
import 'editor_history.dart';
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
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Mount a Flutter frame immediately, before waiting for preferences/auth.
  runApp(const _CueMapBootstrap());
}

class _CueMapBootstrap extends StatefulWidget {
  const _CueMapBootstrap();

  @override
  State<_CueMapBootstrap> createState() => _CueMapBootstrapState();
}

class _CueMapBootstrapState extends State<_CueMapBootstrap> {
  late final Future<SharedPreferences> _ready = _initialize();

  Future<SharedPreferences> _initialize() async {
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
    installCueMapTelemetry();
    return prefs;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SharedPreferences>(
    future: _ready,
    builder: (context, snapshot) {
      final Widget workspace;
      if (snapshot.hasData) {
        final prefs = snapshot.data!;
        workspace = AccountGate(
          workspace: (id, back) => CueMap(prefs, userId: id, onBack: back),
        );
      } else if (snapshot.hasError) {
        workspace = MaterialApp(
          title: cueMapAppName,
          debugShowCheckedModeBanner: false,
          theme: portalTheme(),
          darkTheme: portalTheme(Brightness.dark),
          home: const Scaffold(body: Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CueWaveLogo(size: 88),
              SizedBox(height: 20),
              CueMapWordmark(style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              SizedBox(height: 12),
              Text('Could not start CueMap Pro. Check your connection and reopen the app.',
                textAlign: TextAlign.center),
            ]),
          ))),
        );
      } else {
        workspace = const SizedBox.expand();
      }
      return CueMapLaunchTransition(
        ready: snapshot.hasData || snapshot.hasError,
        workspace: workspace,
        title: cueMapAppName,
        theme: portalTheme(),
        darkTheme: portalTheme(Brightness.dark),
      );
    },
  );
}

class CueMap extends StatefulWidget {
  final SharedPreferences prefs;
  final String userId;
  final VoidCallback? onBack;
  final Map<String, dynamic>? sharedSong;
  final bool sharedEditable;
  final bool allowSharedEdit;
  final String? roadmapId;
  final Future<String> Function(Map<String, dynamic>)? onSharedSave;
  const CueMap(
    this.prefs, {
    super.key,
    this.userId = "local",
    this.onBack,
    this.sharedSong,
    this.sharedEditable = false,
    this.allowSharedEdit = false,
    this.onSharedSave,
    this.roadmapId,
  });
  @override
  State<CueMap> createState() => _CueMapState();
}

class _CueMapState extends State<CueMap> {
  final _personalScaffoldKey = GlobalKey<ScaffoldState>();
  late List<dynamic> songs;
  late Map<String, String> abbreviations;
  late List<dynamic> sets;
  late String theme;
  bool sequence = false;
  bool sharedBusy = false;
  late bool _editingShared = widget.sharedEditable;
  bool _autoRequested = false;
  late final CloudAutosave _cloudSave = CloudAutosave(
    needsSave: () => mounted && _dirty,
    write: _saveSharedOnce,
  );
  bool _allowLeave = false;
  bool _leaveDialog = false;
  String? _saveError;
  String? _roadmapId;
  Map<String, dynamic>? _savedSharedSong;
  final _history = EditorHistory();
  Map? _historySong;
  String? _selectedSectionId;
  int _historyEpoch = 0;

  bool get _shared => widget.sharedSong != null;
  bool get _editable => !_shared || _editingShared;
  bool get _dirty => _shared && _editingShared &&
      (_savedSharedSong == null ||
       jsonEncode(songs.first) != jsonEncode(_savedSharedSong));

  Map<String, dynamic> _copy(Map value) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

  String _snapshot(Map song) => jsonEncode({
    'song': song,
    'labels': abbreviations,
  });

  void _bindHistory(Map song) {
    if (!identical(_historySong, song)) {
      _history.clear();
      _historySong = song;
      _selectedSectionId = null;
      _historyEpoch++;
    }
  }

  void _storeUsedCustomLabels(Map song) {
    if (!_shared) return;
    final saved = roadmapSectionLabels(song);
    for (final section in (song['sections'] as List).whereType<Map>()) {
      final type = '${section['type']}';
      if (sectionFamily(type) == null && abbreviations[type] != null) {
        saved[type] = abbreviations[type]!;
      }
    }
    if (saved.isNotEmpty) song['section_labels'] = saved;
  }

  void _edit(Map song, VoidCallback mutation, {String? field}) {
    if (!_editable || !mounted) return;
    _bindHistory(song);
    final before = _snapshot(song);
    setState(() {
      mutation();
      _storeUsedCustomLabels(song);
      _history.record(before, _snapshot(song), field: field);
      if (_shared && !_dirty) _saveError = null;
    });
    save();
  }

  void _restore(Map song, {required bool redo}) {
    if (!_editable || !mounted) return;
    _bindHistory(song);
    final data = redo
        ? _history.redo(_snapshot(song))
        : _history.undo(_snapshot(song));
    if (data == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final state = jsonDecode(data) as Map;
    setState(() {
      song
        ..clear()
        ..addAll(state['song'] as Map);
      abbreviations = Map<String, String>.from(state['labels'] as Map);
      _historyEpoch++;
      if (_shared && !_dirty) _saveError = null;
      if (!(song['sections'] as List).any(
        (s) => s['section_id'] == _selectedSectionId,
      )) {
        _selectedSectionId = null;
      }
    });
    save();
  }

  void _undo() {
    if (page == 2 && songs.isNotEmpty) {
      _restore(songs[selected] as Map, redo: false);
    }
  }

  void _redo() {
    if (page == 2 && songs.isNotEmpty) {
      _restore(songs[selected] as Map, redo: true);
    }
  }

  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.maybeOf(_personalScaffoldKey.currentContext ?? context)
          ?.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<bool> _saveShared() {
    if (!_shared || !_editingShared || widget.onSharedSave == null) {
      return Future.value(false);
    }
    return _cloudSave.flush();
  }

  Future<bool> _saveSharedOnce() async {
    if (!mounted || !_shared || !_editingShared || widget.onSharedSave == null) return false;
    if (!_dirty) return true;
    final data = _copy(songs.first as Map);
    ensureSectionIds(data);
    setState(() {
      sharedBusy = true;
      _saveError = null;
    });
    try {
      final id = await widget.onSharedSave!(data);
      if (!mounted) return false;
      setState(() {
        _roadmapId = id;
        _savedSharedSong = _copy(data);
      });
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = '$e');
      }
      return false;
    } finally {
      if (mounted) setState(() => sharedBusy = false);
    }
  }

  Future<void> _copyDraft() async {
    final song = songs.first as Map;
    final lines = <String>[
      '${song['title']} — ${song['artist']}',
      'Key: ${song['key']} | ${song['tempo']} BPM | ${song['time']}',
      for (final s in song['sections'])
        '${label(s['type'])} • ${s['type']}${(s['bars'] ?? '').toString().isEmpty ? '' : " (${s['bars']} bars)"}\n${s['cue'] ?? ''}',
      'Writers: ${song['writers']}',
    ];
    try {
      await Clipboard.setData(ClipboardData(text: lines.join('\n\n')));
      _notify('Shared arrangement copied to clipboard.');
    } catch (e) {
      _notify('Unable to copy draft: $e');
    }
  }

  Future<void> _requestLeave() async {
    if (!mounted || _leaveDialog) return;
    if (!_dirty && !sharedBusy) {
      Navigator.of(context).pop();
      return;
    }
    _leaveDialog = true;
    try {
      if (_saveError == null && (_roadmapId != null || _autoRequested)) {
        if (await _saveShared() && mounted && !_dirty) {
          _finishLeave();
          return;
        }
      }
      if (!mounted) return;
      _cloudSave.cancelPending();
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => CueDialog(
          title: const Text('Unsaved team changes'), icon: Icons.edit_note_rounded,
          content: const Text('Your draft has not been saved to the cloud. Retry saving, keep editing, or discard only the unsaved changes.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Keep editing')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Discard')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save and leave')),
          ],
        ),
      );
      if (!mounted || (choice != 'save' && choice != 'discard')) return;
      if (choice == 'save' && (!await _saveShared() || _dirty)) return;
      if (!mounted) return;
      _finishLeave();
    } finally {
      _leaveDialog = false;
    }
  }

  void _finishLeave() {
    _cloudSave.cancelPending();
    setState(() => _allowLeave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    });
  }

  Future<void> _enableSharedEditor() async {
    if (!widget.allowSharedEdit || widget.onSharedSave == null || _editingShared) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Edit shared roadmap'),
        icon: Icons.edit_note,
        content: const Text('Edits save automatically to the team library. Other services using this same arrangement will receive the changes too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Edit roadmap')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _editingShared = true;
      ensureSectionIds(songs.first as Map);
      sequence = true;
    });
    if (_dirty) save();
  }

  Widget _editorShortcuts(Widget child) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _undo,
      const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _undo,
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): _redo,
      const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true): _redo,
      const SingleActivator(LogicalKeyboardKey.keyY, control: true): _redo,
      const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
        if (_shared) { _saveShared(); } else { save(); }
      },
      const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () {
        if (_shared) { _saveShared(); } else { save(); }
      },
    },
    child: Focus(autofocus: true, child: child),
  );
  int page = 0;
  int selected = 0;
  int setIndex = 0;
  String search = '';
  final _personalSearchController = TextEditingController();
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
    _roadmapId = widget.roadmapId;
    if (_shared) {
      songs = [_copy(widget.sharedSong!)];
      abbreviations.addAll(roadmapSectionLabels(widget.sharedSong!));
      if (_roadmapId != null) _savedSharedSong = _copy(widget.sharedSong!);
      if (_editingShared) {
        ensureSectionIds(songs.first as Map);
        if (_roadmapId != null && _dirty) _cloudSave.schedule();
      }
      page = 2;
      sequence = true;
    } else {
      for (final song in songs) {
        ensureSectionIds(song as Map);
      }
      save();
    }
  }

  @override
  void dispose() {
    _cloudSave.dispose();
    _personalSearchController.dispose();
    super.dispose();
  }

  void save() {
    if (_shared) {
      if (_editingShared) {
        _autoRequested = true;
        _cloudSave.schedule();
      }
      return;
    }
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

  String label(String type) => sectionAbbreviation(type, abbreviations);
  Future<String?> ask(String title, String value) async {
    var v = value;
    return showDialog<String>(
      context: (_personalScaffoldKey.currentContext ?? context),
      builder: (ctx) => CueDialog(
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
      context: (_personalScaffoldKey.currentContext ?? context),
      builder: (ctx) => _SequenceDialog(draft: draft, labels: labels),
    );
    if (ok == true && mounted) {
      _edit(song, () {
        song['sections'] = draft;
        ensureSectionIds(song);
        if (_shared) {
          final saved = roadmapSectionLabels(song);
          for (final entry in labels.entries) {
            if (sectionFamily(entry.key) == null && !abbreviations.containsKey(entry.key)) {
              saved[entry.key] = entry.value;
            }
          }
          if (saved.isNotEmpty) song['section_labels'] = saved;
        }
        abbreviations = labels;
        _historyEpoch++;
      });
    }
  }

  Future<void> editSection(Map song, Map section) async {
    _history.breakGroup();
    final result = await showDialog<Map<String, String>>(
      context: _personalScaffoldKey.currentContext ?? context,
      builder: (_) => _CueEditorDialog(section: section),
    );
    if (result == null || !mounted) return;
    if (result['cue'] == (section['cue'] ?? '') &&
        result['bars'] == (section['bars'] ?? '')) return;
    _edit(song, () {
      section['cue'] = result['cue'];
      section['bars'] = result['bars'];
      _historyEpoch++;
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
      key: ValueKey('$selected-$key-$_historyEpoch'),
      initialValue: song[key],
      decoration: InputDecoration(
        labelText: name,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => _edit(song, () => song[key] = v, field: 'metadata:$key'),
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
              Container(
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xffeeeeee)))),
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      constraints: const BoxConstraints(minWidth: 42, minHeight: 36),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xfff7ebd9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(label(s['type']), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xff83531d))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${s['type']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        if ('${s['cue'] ?? ''}${s['bars'] ?? ''}'.isNotEmpty)
                          Text('${s['cue'] ?? ''}${(s['bars'] ?? '').isEmpty ? '' : ' (${s['bars']} bars)'}'),
                      ],
                    )),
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
  // Personal data stays device-local under the existing account storage keys.
  void _openPersonalSong(int index, {bool openSequence = false}) {
    if (index < 0 || index >= songs.length) return;
    _history.clear();
    _historySong = null;
    setState(() {
      selected = index;
      page = 2;
      sequence = openSequence;
    });
  }

  void _duplicatePersonalSong(int index) {
    if (index < 0 || index >= songs.length) return;
    change(() {
      final copy = _copy(songs[index] as Map);
      copy['title'] = '${copy['title']} (copy)';
      for (final section in copy['sections']) {
        section['section_id'] = newSectionId();
      }
      songs.add(copy);
    });
    _notify('Roadmap duplicated.');
  }

  Future<void> _deletePersonalSong(int index) async {
    if (index < 0 || index >= songs.length) return;
    final target = songs[index];
    final answer = await showDialog<bool>(
      context: _personalScaffoldKey.currentContext ?? context,
      builder: (ctx) => CueDialog(
        title: const Text('Delete personal roadmap?'), icon: Icons.delete_outline, tone: CueDialogTone.danger,
        content: Text('Remove ${target['title']} from this device and your personal setlists? This will not affect team songs.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (answer != true || !mounted || index >= songs.length || !identical(songs[index], target)) return;
    change(() {
      songs.removeAt(index);
      for (final set in sets) {
        final ids = (set['songs'] as List).whereType<int>();
        set['songs'] = ids.where((id) => id != index).map((id) => id > index ? id - 1 : id).toList();
      }
      selected = 0;
    });
  }

  ThemeData get _personalTheme => theme == 'Dark'
      ? portalTheme(Brightness.dark)
      : theme == 'Light'
        ? portalTheme(Brightness.light)
        : Theme.of(context);

  Widget _personalCard(Widget child, {EdgeInsets padding = const EdgeInsets.all(18)}) =>
      Card(child: Padding(padding: padding, child: child));

  Widget _personalEmpty(IconData icon, String title, String subtitle, {Widget? action}) =>
      _personalCard(Column(children: [
        const SizedBox(height: 8),
        CircleAvatar(radius: 27, child: Icon(icon, size: 28)),
        const SizedBox(height: 14),
        Text(title, style: _personalTheme.textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: 5),
        Text(subtitle, textAlign: TextAlign.center, style: _personalTheme.textTheme.bodySmall),
        if (action != null) ...[const SizedBox(height: 16), action],
        const SizedBox(height: 8),
      ]));

  Widget _personalHeading(String title, String subtitle, {Widget? action}) =>
      WorkspaceHeading(title, subtitle: subtitle, action: action, large: true);

  Widget _personalScroll(List<Widget> children, {double maxWidth = 1280}) =>
      WorkspacePage(children: children, maxWidth: maxWidth);

  Widget library() {
    final needle = search.trim().toLowerCase();
    final indices = List.generate(songs.length, (i) => i).where((i) {
      final song = songs[i];
      return '${song['title']} ${song['artist']} ${song['key']}'.toLowerCase().contains(needle);
    }).toList();
    indices.sort((a, b) => '${songs[a]['title']}'.toLowerCase().compareTo('${songs[b]['title']}'.toLowerCase()));
    return _personalScroll([
      _personalHeading('Personal roadmaps', 'Your private library on this device.',
        action: FilledButton.icon(onPressed: addSong, icon: const Icon(Icons.add), label: const Text('New roadmap'))),
      const SizedBox(height: 16),
      Text('${songs.length} saved roadmaps · ${sets.length} personal setlists',
        style: _personalTheme.textTheme.bodyMedium),
      const SizedBox(height: 18),
      TextField(
        key: const ValueKey('personal-search'),
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search title, artist or key'),
        onChanged: (v) => setState(() => search = v),
        controller: _personalSearchController,
      ),
      const SizedBox(height: 12),
      if (indices.isEmpty) _personalEmpty(Icons.music_note_outlined,
        songs.isEmpty ? 'No personal roadmaps yet' : 'No matching roadmaps',
        songs.isEmpty ? 'Create your first arrangement here. Your worship team songs remain in the main Songs tab.' : 'Try a different title, artist or key.',
        action: songs.isEmpty ? FilledButton.icon(onPressed: addSong, icon: const Icon(Icons.add), label: const Text('Create roadmap')) : null),
      if (indices.isNotEmpty)
        WorkspacePanel(padding: const EdgeInsets.all(4), child: Column(children: [
          for (var row = 0; row < indices.length; row++) ...[
            if (row > 0) const Divider(height: 1, indent: 14, endIndent: 14),
            _personalSongRow(indices[row]),
          ],
        ])),
    ]);
  }

  Widget _personalSongRow(int i) => LayoutBuilder(builder: (context, box) {
    final buttons = Wrap(spacing: 2, children: [
      TextButton.icon(onPressed: () => export(songs[i] as Map), icon: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: const Text('PDF')),
      IconButton(onPressed: () => _duplicatePersonalSong(i), tooltip: 'Duplicate roadmap', icon: const Icon(Icons.copy_outlined, size: 19)),
      IconButton(onPressed: () => _deletePersonalSong(i), tooltip: 'Delete roadmap', icon: const Icon(Icons.delete_outline, size: 19)),
    ]);
    final tile = ListTile(
      onTap: () => _openPersonalSong(i),
      leading: const WorkspaceGlyph(Icons.music_note_outlined),
      title: Text('${songs[i]['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([
        if ('${songs[i]['artist'] ?? ''}'.trim().isNotEmpty) '${songs[i]['artist']}',
        if ('${songs[i]['key'] ?? ''}'.trim().isNotEmpty) 'Key ${songs[i]['key']}',
        '${(songs[i]['sections'] as List).length} sections',
      ].join(' · ')),
      trailing: const Icon(Icons.chevron_right),
    );
    return box.maxWidth >= 650
      ? Row(children: [Expanded(child: tile), buttons, const SizedBox(width: 8)])
      : Column(children: [tile, Align(alignment: Alignment.centerRight, child: buttons)]);
  });

  Widget _historyActions() => Wrap(
    spacing: 2,
    children: [
      IconButton(
        tooltip: 'Undo arrangement change',
        onPressed: _history.canUndo ? _undo : null,
        icon: const Icon(Icons.undo),
      ),
      IconButton(
        tooltip: 'Redo arrangement change',
        onPressed: _history.canRedo ? _redo : null,
        icon: const Icon(Icons.redo),
      ),
    ],
  );

  void _selectSection(Map section) {
    if (_selectedSectionId != section['section_id']) {
      _history.breakGroup();
      setState(() => _selectedSectionId = section['section_id'] as String?);
    }
  }

  void _appendSection(Map song, String type) {
    final section = {
      'type': type,
      'section_id': newSectionId(),
      'cue': '',
      'bars': '',
    };
    _edit(song, () {
      (song['sections'] as List).add(section);
      _selectedSectionId = section['section_id'];
    });
  }

  void _duplicateSection(Map song, Map section) {
    final sections = song['sections'] as List;
    final index = sections.indexOf(section);
    if (index < 0) return;
    final copied = {..._copy(section), 'section_id': newSectionId()};
    _edit(song, () {
      sections.insert(index + 1, copied);
      _selectedSectionId = copied['section_id'] as String;
    });
  }

  Future<void> _removeSection(Map song, Map section) async {
    final ok = await showDialog<bool>(
      context: _personalScaffoldKey.currentContext ?? context,
      builder: (ctx) => CueDialog(
        title: const Text('Remove section?'), icon: Icons.remove_circle_outline, tone: CueDialogTone.danger,
        content: Text('Remove ${section['type']} from this arrangement? You can undo this before leaving the editor.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _edit(song, () {
      (song['sections'] as List).remove(section);
      if (_selectedSectionId == section['section_id']) _selectedSectionId = null;
    });
  }

  Future<void> _changeType(Map song, Map section) async {
    _history.breakGroup();
    final type = await showDialog<String>(
      context: _personalScaffoldKey.currentContext ?? context,
      builder: (ctx) => CueDialog(
        title: const Text('Change section'),
        icon: Icons.swap_horiz,
        content: SectionPalette(
          labels: abbreviations,
          onPick: (value) => Navigator.pop(ctx, value),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel'))],
      ),
    );
    if (type != null && mounted) {
      _edit(song, () => section['type'] = type);
    }
  }

  Future<void> _sectionProperties(Map song, Map section) async {
    _selectSection(section);
    final action = await showDialog<String>(
      context: _personalScaffoldKey.currentContext ?? context,
      builder: (ctx) => CueChoiceDialog(
        title: Text('${section['type']} • Section properties'),
        children: [
          CueChoiceTile(icon: Icons.edit_outlined, title: 'Edit cues and bars', onTap: () => Navigator.pop(ctx, 'edit')),
          CueChoiceTile(icon: Icons.swap_horiz, title: 'Change section type', onTap: () => Navigator.pop(ctx, 'type')),
          CueChoiceTile(icon: Icons.copy_outlined, title: 'Duplicate section', onTap: () => Navigator.pop(ctx, 'duplicate')),
          CueChoiceTile(icon: Icons.delete_outline, title: 'Remove section', onTap: () => Navigator.pop(ctx, 'delete'), destructive: true),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'edit':
        await editSection(song, section);
        break;
      case 'type':
        await _changeType(song, section);
        break;
      case 'duplicate':
        _duplicateSection(song, section);
        break;
      case 'delete':
        await _removeSection(song, section);
        break;
    }
  }

  Widget _palette(Map song) => Card(
    child: ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text('Add section', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.titleMedium),
        const SizedBox(height: 4),
        const Text('Tap to append', style: TextStyle(fontSize: 12)),
        const SizedBox(height: 12),
        SectionPalette(
          labels: abbreviations,
          families: const ['Verse', 'Chorus', 'Bridge', 'Pre-Chorus', 'Intro', 'Outro', 'Refrain', 'Turnaround', 'Instrumental', 'Tag'],
          onPick: (type) => _appendSection(song, type),
        ),
        TextButton.icon(
          onPressed: () => addSection(song),
          icon: const Icon(Icons.apps),
          label: const Text('All sections'),
        ),
      ],
    ),
  );

  Widget _inspector(Map song) {
    final sections = song['sections'] as List;
    Map? active;
    for (final s in sections) {
      if (s['section_id'] == _selectedSectionId) {
        active = s as Map;
        break;
      }
    }
    final section = active;
    return Card(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Section details', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (section == null)
            const Text('Select a cue or section badge in the roadmap to view its details.')
          else ...[
            Text('${section['type']}', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('Section ${sections.indexOf(section) + 1} of ${sections.length}'),
            const Divider(height: 24),
            Text('Bars: ${(section['bars'] ?? '').toString().isEmpty ? 'Not set' : section['bars']}'),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => editSection(song, section),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit cues'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _changeType(song, section),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Change type'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _duplicateSection(song, section),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Duplicate'),
            ),
            TextButton.icon(
              onPressed: () => _removeSection(song, section),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove'),
            ),
          ],
          const Divider(height: 28),
          Text('Arrangement', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('${sections.length} sections'),
          Text('Key: ${song['key']}'),
          Text('Tempo: ${song['tempo']} BPM'),
          Text('Time: ${song['time']}'),
          TextButton.icon(
            onPressed: () => setState(() => sequence = false),
            icon: const Icon(Icons.music_note),
            label: const Text('Song information'),
          ),
        ],
      ),
    );
  }

  Widget _paper(Map song) {
    final sections = song['sections'] as List;
    return ListView(
      key: PageStorageKey('sequence-$selected'),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: DefaultTextStyle(
                  style: const TextStyle(color: Colors.black, fontSize: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${song['title']}', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                      if ('${song['artist']}'.isNotEmpty) Text('${song['artist']}'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          Text('Key: ${song['key']}'),
                          Text('Tempo: ${song['tempo']} BPM'),
                          Text('Time: ${song['time']}'),
                        ],
                      ),
                      const Divider(color: Colors.black26, height: 24),
                      if (sections.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('No sections yet. Open the sequence builder to start.')),
                        ),
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: sections.length,
                        onReorder: (a, b) => _edit(song, () {
                          if (b > a) b--;
                          sections.insert(b, sections.removeAt(a));
                        }),
                        itemBuilder: (ctx, i) {
                          final s = sections[i] as Map;
                          final id = s['section_id'] as String;
                          final selectedRow = id == _selectedSectionId;
                          return Padding(
                            key: ValueKey(id),
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(30),
                                  onTap: () { _selectSection(s); _changeType(song, s); },
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: selectedRow ? const Color(0xffe8eef8) : Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: selectedRow ? const Color(0xff294e80) : Colors.black87),
                                    ),
                                    child: Text(label(s['type']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black, fontSize: 11)),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(left: 2, bottom: 3),
                                        child: Text('${s['type']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87)),
                                      ),
                                      TextFormField(
                                        key: ValueKey('cue-$id-$_historyEpoch'),
                                        initialValue: (s['cue'] ?? '').toString(),
                                        minLines: 1,
                                        maxLines: null,
                                        style: const TextStyle(color: Colors.black, fontSize: 13),
                                        cursorColor: Colors.black,
                                        onTap: () => _selectSection(s),
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: selectedRow ? const Color(0xfff5f7fb) : Colors.white,
                                          isDense: true,
                                          hintText: 'Add cue…',
                                          hintStyle: const TextStyle(color: Colors.black45, fontSize: 12),
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: BorderSide(color: selectedRow ? const Color(0xff294e80) : ((s['cue'] ?? '').isEmpty ? Colors.black26 : Colors.black87)),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: const BorderSide(color: Color(0xff294e80), width: 1.5),
                                          ),
                                        ),
                                        onChanged: (v) => _edit(song, () => s['cue'] = v, field: 'cue:$id'),
                                      ),
                                      if ((s['bars'] ?? '').toString().isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(left: 6, top: 3),
                                          child: Text('${s['bars']} bars', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
                                  padding: const EdgeInsets.all(6),
                                  tooltip: 'Section properties',
                                  icon: const Icon(Icons.tune, color: Colors.black54, size: 20),
                                  onPressed: () => _sectionProperties(song, s),
                                ),
                                ReorderableDragStartListener(
                                  index: i,
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                                    child: Icon(Icons.drag_handle, color: Colors.black54, size: 20),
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
                          icon: const Icon(Icons.add, color: Color(0xff294e80)),
                          label: const Text('Add sections', style: TextStyle(color: Color(0xff294e80))),
                        ),
                      ),
                      if ('${song['writers']}'.isNotEmpty) Text('Writers: ${song['writers']}'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget editor() {
    if (songs.isEmpty) {
      return Center(
        child: FilledButton(onPressed: addSong, child: const Text('Create a song')),
      );
    }
    final song = songs[selected] as Map;
    _bindHistory(song);
    final sections = song['sections'] as List;
    if (!sequence) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: Text('Song information', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.headlineSmall)),
                    _historyActions(),
                  ]),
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
                    onPressed: () {
                      _history.breakGroup();
                      setState(() => sequence = true);
                    },
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(sections.isEmpty ? 'Create sequence' : 'Open sequence'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1480),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (_shared ? Theme.of(context) : _personalTheme).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.library_music_outlined, color: (_shared ? Theme.of(context) : _personalTheme).colorScheme.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${song['title']}'.trim().isEmpty ? 'Untitled arrangement' : '${song['title']}', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.headlineSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('${sections.length} sections • ${song['key']} • ${song['tempo']} BPM', style: (_shared ? Theme.of(context) : _personalTheme).textTheme.bodySmall),
                    ],
                  ),
                ),
                _historyActions(),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () { _history.breakGroup(); setState(() => sequence = false); },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Song info'),
                  ),
                  FilledButton.icon(
                    onPressed: () => addSection(song),
                    icon: const Icon(Icons.add),
                    label: const Text('Sequence builder'),
                  ),
                  if (!_shared)
                    OutlinedButton.icon(
                      onPressed: () => export(song),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Export PDF'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final left = box.maxWidth >= 850;
                  final right = box.maxWidth >= 1140;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (left) ...[
                          SizedBox(width: 224, child: _palette(song)),
                          const SizedBox(width: 10),
                        ],
                        Expanded(child: _paper(song)),
                        if (right) ...[
                          const SizedBox(width: 10),
                          SizedBox(width: 236, child: _inspector(song)),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget settings() => _personalScroll([
    _personalHeading('Personal settings', 'Customize your roadmap workspace.'),
    const SizedBox(height: 16),
    _personalCard(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.contrast),
        const SizedBox(width: 10),
        Expanded(child: Text('Appearance', style: _personalTheme.textTheme.titleLarge)),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final value in ['System', 'Light', 'Dark'])
          ChoiceChip(label: Text(value == 'System' ? 'Match app' : value), selected: theme == value,
            onSelected: (_) => change(() => theme = value)),
      ]),
    ])),
    const SizedBox(height: 18),
    _personalHeading('Section abbreviations', 'Choose the letters used on your roadmaps.',
      action: OutlinedButton.icon(
        onPressed: () async {
          final name = await ask('Section name', '');
          if (!mounted || name == null || name.trim().isEmpty) return;
          final ab = await ask('Abbreviation', '');
          if (mounted && ab != null && ab.trim().isNotEmpty) change(() => abbreviations[name.trim()] = ab.trim());
        }, icon: const Icon(Icons.add), label: const Text('Add section'))),
    const SizedBox(height: 8),
    LayoutBuilder(builder: (context, box) {
      final entries = abbreviations.entries.toList();
      Widget row(MapEntry<String,String> entry) => Card(
        child: ListTile(
          leading: Container(width: 44, height: 40, alignment: Alignment.center,
            decoration: BoxDecoration(color: _personalTheme.colorScheme.primaryContainer, borderRadius: BorderRadius.circular(9)),
            child: Text(entry.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _personalTheme.colorScheme.onPrimaryContainer, fontWeight: FontWeight.w600))),
          title: Text(entry.key),
          trailing: const Icon(Icons.edit_outlined, size: 18),
          onTap: () async {
            final value = await ask(entry.key, entry.value);
            if (mounted && value != null && value.trim().isNotEmpty) change(() => abbreviations[entry.key] = value.trim());
          },
        ),
      );
      final columns = box.maxWidth >= 720 ? 2 : 1;
      final width = (box.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(spacing: 12, runSpacing: 2, children: [for (final entry in entries) SizedBox(width: width, child: row(entry))]);
    }),
    const SizedBox(height: 12),
    Align(alignment: Alignment.centerLeft, child: TextButton.icon(
      onPressed: () => change(() => abbreviations = {
        ...defaults,
        ...Map.fromEntries(abbreviations.entries.where((e) => !defaults.containsKey(e.key))),
      }),
      icon: const Icon(Icons.restart_alt), label: const Text('Restore default abbreviations'))),
  ]);

  List<int> _localSetSongs(Map set) => (set['songs'] as List)
      .whereType<int>().where((i) => i >= 0 && i < songs.length).toList();

  Future<void> _addToPersonalSet(Map set) async {
    final current = _localSetSongs(set);
    final available = List.generate(songs.length, (i) => i).where((i) => !current.contains(i)).toList();
    final index = await showDialog<int>(
      context: _personalScaffoldKey.currentContext ?? context,
      builder: (ctx) => CueChoiceDialog(
        title: const Text('Add roadmap to setlist'),
        children: [
          if (available.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('No additional personal roadmaps available.')),
          for (final i in available) CueChoiceTile(onTap: () => Navigator.pop(ctx, i), title: '${songs[i]['title']}', icon: Icons.library_music_outlined),
          CueChoiceTile(onTap: () => Navigator.pop(ctx), title: 'Cancel', icon: Icons.close, showChevron: false),
        ],
      ),
    );
    if (mounted && index != null && index >= 0 && index < songs.length && sets.contains(set)) {
      change(() => set['songs'] = [...current, index]);
    }
  }

  Future<void> _newPersonalSet() async {
    final name = await ask('Setlist name', '');
    if (mounted && name != null && name.trim().isNotEmpty) {
      change(() => sets.add({'name': name.trim(), 'songs': <int>[]}));
    }
  }

  Widget setlists() => _personalScroll([
    _personalHeading('Personal setlists', 'Organize your device-only arrangements.',
      action: FilledButton.icon(onPressed: _newPersonalSet, icon: const Icon(Icons.add), label: const Text('New setlist'))),
    const SizedBox(height: 16),
    if (sets.isEmpty) _personalEmpty(Icons.queue_music, 'No personal setlists yet', 'Create a setlist to group your arrangements.',
      action: OutlinedButton.icon(onPressed: _newPersonalSet, icon: const Icon(Icons.add), label: const Text('Create setlist'))),
    for (final raw in sets.whereType<Map>()) Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: const CircleAvatar(child: Icon(Icons.queue_music)),
        title: Text('${raw['name']}'),
        subtitle: Text('${_localSetSongs(raw).length} songs'),
        children: [
          if (_localSetSongs(raw).isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('This setlist has no songs.')),
          for (final i in _localSetSongs(raw)) ListTile(
            leading: const Icon(Icons.music_note_outlined),
            title: Text('${songs[i]['title']}'),
            subtitle: Text('${songs[i]['artist'] ?? ''}'),
            onTap: () => _openPersonalSong(i),
            trailing: IconButton(tooltip: 'Remove from setlist', icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => change(() => (raw['songs'] as List).remove(i))),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Align(
            alignment: Alignment.centerLeft, child: OutlinedButton.icon(
              onPressed: () => _addToPersonalSet(raw), icon: const Icon(Icons.add), label: const Text('Add roadmap')),
          )),
        ],
      ),
    ),
  ]);

  Widget _personalLive() {
    if (songs.isEmpty) return _personalScroll([
      _personalHeading('Personal live view', 'Open a saved personal arrangement.'),
      const SizedBox(height: 16),
      _personalEmpty(Icons.music_note_outlined, 'Nothing to display yet', 'Create a personal roadmap to use this view.',
        action: FilledButton.icon(onPressed: addSong, icon: const Icon(Icons.add), label: const Text('New roadmap'))),
    ]);
    final index = selected.clamp(0, songs.length - 1).toInt();
    return _personalScroll([
      _personalHeading('Personal live view', 'Choose an arrangement to follow.'),
      const SizedBox(height: 14),
      _personalCard(DropdownButtonFormField<int>(
        initialValue: index, isExpanded: true,
        decoration: const InputDecoration(labelText: 'Current roadmap', prefixIcon: Icon(Icons.library_music_outlined)),
        items: [for (var i = 0; i < songs.length; i++) DropdownMenuItem(value: i, child: Text('${songs[i]['title']}', maxLines: 1, overflow: TextOverflow.ellipsis))],
        onChanged: (i) {if (i != null) setState(() => selected = i);},
      )),
      const SizedBox(height: 12),
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 740), child: preview(songs[index] as Map))),
      Align(alignment: Alignment.center, child: OutlinedButton.icon(onPressed: () => export(songs[index] as Map),
        icon: const Icon(Icons.picture_as_pdf), label: const Text('Export PDF'))),
    ]);
  }

  void _personalDestination(int destination) {
    if (destination == 0) {
      _backToDashboard();
      return;
    }
    final next = [0, 1, 3, 4, 5][destination];
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (page == 2 && next != 2) {
        _history.clear();
        _historySong = null;
      }
      page = next;
    });
  }

  void _backToDashboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    save();
    if (widget.onBack != null) {
      widget.onBack!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_shared) {
      final statusColor = _saveError != null
          ? Theme.of(context).colorScheme.error
          : _dirty
              ? Theme.of(context).colorScheme.tertiary
              : Theme.of(context).colorScheme.primary;
      final editableBody = _editingShared ? Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            color: Theme.of(context).colorScheme.surface,
            child: Row(
              children: [
                if (sharedBusy)
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Icon(_saveError != null ? Icons.error_outline : _dirty ? Icons.edit_outlined : Icons.cloud_done_outlined, color: statusColor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sharedBusy ? 'Saving to cloud…' : _saveError != null ? 'Save failed • Draft kept here' : _dirty ? (_roadmapId == null && !_autoRequested ? 'New arrangement • edit to autosave' : 'Changes pending • Autosave') : 'Saved to team',
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          if (_saveError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_saveError!, maxLines: 2, overflow: TextOverflow.ellipsis),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(onPressed: _copyDraft, icon: const Icon(Icons.copy_outlined), label: const Text('Copy draft')),
                          TextButton(
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (ctx) => CueDialog(
                                title: const Text('Save failed'), icon: Icons.error_outline, tone: CueDialogTone.danger,
                                content: SingleChildScrollView(child: Text('$_saveError\n\nYour unsaved changes remain here. Copy the draft before reopening the latest team version.')),
                                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
                              ),
                            ),
                            child: const Text('Details'),
                          ),
                          TextButton(onPressed: sharedBusy ? null : _saveShared, child: const Text('Retry save')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(child: editor()),
        ],
      ) : const SizedBox.shrink();
      final scaffold = Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _requestLeave),
          title: Text(_editingShared ? 'Roadmap' : 'Roadmap • View only', maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            if (!_editingShared && widget.allowSharedEdit && widget.onSharedSave != null)
              TextButton.icon(
                key: const ValueKey('roadmap-enable-edit'),
                onPressed: _enableSharedEditor,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit roadmap'),
              ),
            if (_editingShared && _dirty)
              TextButton(
                onPressed: sharedBusy ? null : _saveShared,
                child: Text(sharedBusy ? 'Saving…' : 'Save now'),
              ),
            if (_roadmapId != null && _savedSharedSong != null)
              IconButton(
                tooltip: 'My personal notes (saved roadmap)',
                icon: const Icon(Icons.sticky_note_2_outlined, color: Colors.purple),
                onPressed: sharedBusy
                    ? null
                    : () {
                        final saved = _copy(_savedSharedSong!);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PersonalNotes(
                              roadmapId: _roadmapId!,
                              song: saved,
                              onExport: (notes) => export(saved, notes: notes),
                            ),
                          ),
                        );
                      },
              ),
            IconButton(
              onPressed: sharedBusy ? null : () => export(songs.first),
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: 'Export PDF',
            ),
          ],
        ),
        body: _editingShared
              ? editableBody
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 740),
                        child: preview(songs.first),
                      ),
                    ),
                  ],
                ),
      );
      return PopScope<Object?>(
        canPop: _allowLeave || (!_dirty && !sharedBusy),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _requestLeave();
        },
        child: _editingShared ? _editorShortcuts(scaffold) : scaffold,
      );
    }
    final hasDashboard = widget.onBack != null || Navigator.of(context).canPop();
    final selectedDestination = switch (page) { 3 => 2, 4 => 3, 5 => 4, _ => 1 };
    final localTheme = _personalTheme;
    final title = switch (page) {
      2 => 'Edit personal roadmap',
      3 => 'Personal setlists',
      4 => 'Personal live view',
      5 => 'Personal settings',
      _ => 'Personal workspace',
    };
    // This route shares the portal's Navigator, theme foundation and
    // ScaffoldMessenger. No nested MaterialApp and no legacy drawer.
    return Theme(
      data: localTheme,
      child: LayoutBuilder(builder: (innerContext, box) {
        final wide = box.maxWidth >= 650;
        final globalSidebar = WorkspaceShellScope.hasDesktopSidebar(innerContext);
        final desktop = globalSidebar || box.maxWidth >= workspaceDesktopWidth;
        final destinations = [
          if (hasDashboard) const WorkspaceDestination('Home', Icons.home_outlined),
          const WorkspaceDestination('Roadmaps', Icons.library_music_outlined),
          const WorkspaceDestination('Setlists', Icons.queue_music),
          const WorkspaceDestination('Live', Icons.play_circle_outline),
          const WorkspaceDestination('Settings', Icons.settings_outlined),
        ];
        final selected = hasDashboard ? selectedDestination : selectedDestination - 1;
        void select(int i) => _personalDestination(hasDashboard ? i : i + 1);
        return Row(children: [
          if (desktop && !globalSidebar)
            WorkspaceSidebar(title: cueMapAppName, width: box.maxWidth >= workspaceExpandedSidebarWidth ? 224 : 188,
              compact: box.maxWidth < workspaceExpandedSidebarWidth, contextLabel: 'Private library',
              destinations: destinations, bottomDestinationIndex: destinations.length - 1,
              selectedIndex: selected, onSelected: select),
          Expanded(key: const ValueKey('personal-main'), child: Scaffold(
          key: _personalScaffoldKey,
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leadingWidth: hasDashboard && wide ? 150 : null,
            leading: hasDashboard
              ? wide
                ? TextButton.icon(
                    key: const ValueKey('personal-back-dashboard'),
                    onPressed: _backToDashboard,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Dashboard'),
                  )
                : IconButton(
                    key: const ValueKey('personal-back-dashboard'),
                    tooltip: 'Back to dashboard',
                    onPressed: _backToDashboard,
                    icon: const Icon(Icons.arrow_back),
                  )
              : null,
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              if (page == 2)
                IconButton(onPressed: () => _personalDestination(1), tooltip: 'Back to personal roadmaps', icon: const Icon(Icons.library_music_outlined)),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: Column(children: [
              if (globalSidebar)
                Material(
                  color: localTheme.colorScheme.surface,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Wrap(spacing: 8, runSpacing: 6, children: [
                        for (var i = hasDashboard ? 1 : 0; i < destinations.length; i++)
                          ChoiceChip(
                            avatar: Icon(destinations[i].icon, size: 16),
                            label: Text(destinations[i].label),
                            selected: selected == i,
                            onSelected: (_) => select(i),
                          ),
                      ])),
                    const Divider(height: 1),
                  ]),
                ),
              Expanded(child: switch (page) {
                2 => _editorShortcuts(editor()),
                3 => setlists(),
                4 => _personalLive(),
                5 => settings(),
                _ => library(),
              }),
            ]),
          ),
          bottomNavigationBar: desktop ? null : WorkspaceBottomNav(
            destinations: destinations, selectedIndex: selected, onSelected: select),
          )),
        ]);
      }),
    );
  }
}

class _CueEditorDialog extends StatefulWidget {
  const _CueEditorDialog({required this.section});
  final Map section;

  @override
  State<_CueEditorDialog> createState() => _CueEditorDialogState();
}

class _CueEditorDialogState extends State<_CueEditorDialog> {
  late final TextEditingController _cue;
  late final TextEditingController _bars;

  @override
  void initState() {
    super.initState();
    _cue = TextEditingController(text: (widget.section['cue'] ?? '').toString());
    _bars = TextEditingController(text: (widget.section['bars'] ?? '').toString());
  }

  @override
  void dispose() {
    _cue.dispose();
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CueDialog(
    title: Text('${widget.section['type']} • Musical cues'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _cue,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Musical instructions'),
            ),
            const SizedBox(height: 12),
            DropdownButton<String>(
              isExpanded: true,
              hint: const Text('Append preset cue'),
              items: cues.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) {
                if (v == null) return;
                final next = _cue.text.isEmpty ? v : '${_cue.text}\n$v';
                _cue.value = TextEditingValue(
                  text: next,
                  selection: TextSelection.collapsed(offset: next.length),
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bars,
              decoration: const InputDecoration(labelText: 'Bars (optional)'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: () => Navigator.pop(context, {'cue': _cue.text, 'bars': _bars.text}),
        child: const Text('Apply'),
      ),
    ],
  );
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

  Future<void> _changeDraftType(Map<String, dynamic> section) async {
    final type = await showDialog<String>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Change section'),
        icon: Icons.swap_horiz,
        content: SectionPalette(
          labels: widget.labels,
          onPick: (choice) => Navigator.pop(ctx, choice),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel'))],
      ),
    );
    if (type != null && mounted) setState(() => section['type'] = type);
  }

  Future<void> custom() async {
    String name = '', abbr = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Add new label'), icon: Icons.label_outline,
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
        'Arrangement • ${widget.draft.length} sections',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(12),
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
                              title: Row(children: [
                                Container(
                                  constraints: const BoxConstraints(minWidth: 35),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Theme.of(ctx).colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(sectionAbbreviation('${s['type']}', widget.labels),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Theme.of(ctx).colorScheme.onPrimaryContainer, fontWeight: FontWeight.w700, fontSize: 12)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text('${s['type']}', maxLines: 2, overflow: TextOverflow.ellipsis)),
                              ]),
                              subtitle: (s['cue'] ?? '').toString().isEmpty
                                  ? null
                                  : Text(
                                      s['cue'].toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              trailing: PopupMenuButton<String>(
                                icon: const Icon(Icons.more_horiz),
                                tooltip: 'Section options',
                                onSelected: (v) {
                                  if (v == 'type') {
                                    _changeDraftType(s);
                                    return;
                                  }
                                  setState(() {
                                    final index = widget.draft.indexOf(s);
                                    if (index < 0) return;
                                    if (v == 'duplicate') {
                                      widget.draft.insert(index + 1, {
                                        ...Map<String, dynamic>.from(s),
                                        'section_id': newSectionId(),
                                      });
                                    } else if (v == 'remove') {
                                      widget.draft.removeAt(index);
                                    } else if (v == 'up' && index > 0) {
                                      widget.draft.insert(index - 1, widget.draft.removeAt(index));
                                    } else if (v == 'down' && index + 1 < widget.draft.length) {
                                      widget.draft.insert(index + 1, widget.draft.removeAt(index));
                                    }
                                  });
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'type', child: Text('Change type / number')),
                                  const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                                  if (i > 0) const PopupMenuItem(value: 'up', child: Text('Move up')),
                                  if (i + 1 < widget.draft.length) const PopupMenuItem(value: 'down', child: Text('Move down')),
                                  const PopupMenuItem(value: 'remove', child: Text('Remove')),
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
  Widget palette() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Section library', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Scrollbar(
            controller: rightScroll,
            child: ListView(
              controller: rightScroll,
              padding: const EdgeInsets.all(12),
              children: [
                SectionPalette(
                  labels: widget.labels,
                  onPick: append,
                  onCustom: custom,
                  draggable: true,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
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
              ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: CueDialogHeader(
                  title: const Text('Sequence builder'),
                  icon: Icons.queue_music,
                  dense: true,
                  trailing: IconButton(
                    tooltip: 'Close sequence',
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tap a section or its number to add it. Drag to change the order.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: LayoutBuilder(builder: (context, box) => box.maxWidth < 640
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
                          Expanded(flex: 6, child: current()),
                          const SizedBox(width: 14),
                          Expanded(flex: 5, child: palette()),
                        ],
                      )),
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
                    child: const Text('Done'),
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
