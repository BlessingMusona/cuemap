import 'package:flutter/material.dart';

import 'main.dart' show defaults;

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

Future<void> openTeamService(
  BuildContext context,
  String teamId,
  String serviceId,
  bool editable,
) async {
  final db = Supabase.instance.client;
  try {
    final row = await db
        .from('setlists')
        .select()
        .eq('team_id', teamId)
        .eq('id', serviceId)
        .single();
    final songs = await db
        .from('roadmaps')
        .select('id,data')
        .eq('team_id', teamId);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _SetlistEditor(
          teamId: teamId,
          editable: editable,
          row: row,
          songs: songs,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
  }
}

class TeamSetlists extends StatefulWidget {
  final String teamId;
  final bool editable;
  const TeamSetlists({super.key, required this.teamId, required this.editable});
  @override
  State<TeamSetlists> createState() => _TeamSetlistsState();
}

class _TeamSetlistsState extends State<TeamSetlists> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> rows;
  Future<List<Map<String, dynamic>>> load() async => await db
      .from('setlists')
      .select()
      .eq('team_id', widget.teamId)
      .order('service_date', ascending: true);
  @override
  void initState() {
    super.initState();
    rows = load();
  }

  void refresh() {
    if (mounted)
      setState(() {
        rows = load();
      });
  }

  void error(Object e) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
  }

  Future<void> open([Map<String, dynamic>? row]) async {
    try {
      final songs = await db
          .from('roadmaps')
          .select('id,data')
          .eq('team_id', widget.teamId);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _SetlistEditor(
            teamId: widget.teamId,
            editable: widget.editable,
            row: row,
            songs: songs,
          ),
        ),
      );
      refresh();
    } catch (e) {
      error(e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Team setlists'),
      actions: [
        IconButton(onPressed: refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    floatingActionButton: widget.editable
        ? FloatingActionButton.extended(
            onPressed: () => open(),
            icon: const Icon(Icons.add),
            label: const Text('New setlist'),
          )
        : null,
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: rows,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final upcoming = s.data!
            .where(
              (r) =>
                  !(DateTime.tryParse('${r['service_date']}') ?? DateTime(1900))
                      .isBefore(today),
            )
            .toList();
        final past = s.data!
            .where((r) => !upcoming.contains(r))
            .toList()
            .reversed;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (s.data!.isEmpty) const Text('No setlists yet.'),
            for (final group in [upcoming, past]) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  identical(group, upcoming)
                      ? "Upcoming services"
                      : "Past services",
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final r in group)
                Card(
                  child: ListTile(
                    title: Text('${r['name']}'),
                    subtitle: Text(
                      '${MaterialLocalizations.of(context).formatFullDate(DateTime.tryParse('${r['service_date']}') ?? DateTime(1900))} • ${(r['song_ids'] as List).length} songs',
                    ),
                    onTap: () => open(r),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}

class _SetlistEditor extends StatefulWidget {
  final String teamId;
  final bool editable;
  final Map<String, dynamic>? row;
  final List<Map<String, dynamic>> songs;
  const _SetlistEditor({
    required this.teamId,
    required this.editable,
    required this.row,
    required this.songs,
  });
  @override
  State<_SetlistEditor> createState() => _SetlistEditorState();
}

class _SetlistEditorState extends State<_SetlistEditor> {
  final db = Supabase.instance.client;
  late String name;
  late DateTime date;
  late List<String> ids;
  String? id;
  dynamic revision;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    final r = widget.row;
    name = r?['name'] as String? ?? '';
    date = DateTime.tryParse('${r?['service_date']}') ?? DateTime.now();
    ids = List<String>.from(r?['song_ids'] ?? []);
    id = r?['id'] as String?;
    revision = r?['revision'];
  }

  Map<String, dynamic> song(String id) => Map<String, dynamic>.from(
    widget.songs.firstWhere(
          (r) => r['id'] == id,
          orElse: () => {
            'data': {'title': 'Unavailable song', 'sections': []},
          },
        )['data']
        as Map,
  );
  String get dateText => date.toIso8601String().split('T').first;
  void message(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> save() async {
    if (busy || !widget.editable) return;
    if (name.trim().isEmpty) {
      message('Enter a setlist name.');
      return;
    }
    setState(() => busy = true);
    try {
      final values = {
        'name': name.trim(),
        'service_date': dateText,
        'song_ids': ids,
      };
      final Map<String, dynamic> r;
      if (id == null) {
        r = await db
            .from('setlists')
            .insert({...values, 'team_id': widget.teamId})
            .select('id,revision')
            .single();
      } else {
        final changed = await db
            .from('setlists')
            .update(values)
            .eq('id', id!)
            .eq('team_id', widget.teamId)
            .eq('revision', revision)
            .select('id,revision');
        if (changed.isEmpty)
          throw StateError(
            'Setlist changed or access was removed. Reopen the latest version.',
          );
        r = changed.first;
      }
      id = r['id'] as String;
      revision = r['revision'];
      message('Setlist saved');
    } catch (e) {
      message('$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Add song'),
        children: [
          for (final r in widget.songs)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, r['id'] as String),
              child: Text('${song(r['id'] as String)['title']}'),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => ids.add(picked));
  }

  Future<void> export() async {
    try {
      final doc = pw.Document();
      for (final key in ids) {
        final s = song(key);
        doc.addPage(
          pw.MultiPage(
            build: (_) => [
              pw.Text('${s['title']}', style: pw.TextStyle(fontSize: 24)),
              pw.Text('Key: ${s['key'] ?? ''}   Tempo: ${s['tempo'] ?? ''}'),
              pw.SizedBox(height: 12),
              for (final raw in (s['sections'] as List? ?? []))
                pw.Padding(
                  padding: const pw.EdgeInsets.all(5),
                  child: pw.Text('${raw['type']}    ${raw['cue'] ?? ''}'),
                ),
            ],
          ),
        );
      }
      await Printing.sharePdf(bytes: await doc.save(), filename: 'setlist.pdf');
    } catch (e) {
      message('$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Setlist'),
      actions: [
        if (widget.editable)
          TextButton(onPressed: busy ? null : save, child: const Text('Save')),
        IconButton(
          onPressed: ids.isEmpty ? null : export,
          icon: const Icon(Icons.picture_as_pdf),
          tooltip: 'Export shared cues',
        ),
      ],
    ),
    body: AbsorbPointer(
      absorbing: busy,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextFormField(
                  initialValue: name,
                  readOnly: !widget.editable,
                  onChanged: (v) => name = v,
                  decoration: const InputDecoration(labelText: 'Service name'),
                ),
                ListTile(
                  title: Text(dateText),
                  trailing: widget.editable
                      ? const Icon(Icons.calendar_today)
                      : null,
                  onTap: !widget.editable
                      ? null
                      : () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (d != null && mounted) setState(() => date = d);
                        },
                ),
                Wrap(
                  spacing: 12,
                  children: [
                    if (widget.editable)
                      OutlinedButton(
                        onPressed: add,
                        child: const Text('Add song'),
                      ),
                    FilledButton(
                      onPressed: ids.isEmpty
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => _LiveSet(
                                  ids: List.of(ids),
                                  songs: ids.map(song).toList(),
                                ),
                              ),
                            ),
                      child: const Text('Live worship mode'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: widget.editable,
              itemCount: ids.length,
              onReorder: (a, b) {
                if (!widget.editable) return;
                setState(() {
                  if (b > a) b--;
                  ids.insert(b, ids.removeAt(a));
                });
              },
              itemBuilder: (context, i) => ListTile(
                key: ValueKey(i),
                title: Text('${song(ids[i])['title']}'),
                subtitle: Text('Key: ${song(ids[i])['key'] ?? ''}'),
                leading: Text('${i + 1}'),
                trailing: widget.editable
                    ? IconButton(
                        onPressed: () => setState(() => ids.removeAt(i)),
                        icon: const Icon(Icons.remove_circle_outline),
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _LiveSet extends StatefulWidget {
  final List<String> ids;
  final List<Map<String, dynamic>> songs;
  const _LiveSet({required this.ids, required this.songs});
  @override
  State<_LiveSet> createState() => _LiveSetState();
}

class _LiveSetState extends State<_LiveSet> {
  int index = 0;
  bool visible = true;
  double textSize = 20;
  final db = Supabase.instance.client;
  late Future<Map<String, String>> notes;
  Future<Map<String, String>> load() async {
    final rows = await db
        .from('personal_notes')
        .select('section_id,body')
        .eq('roadmap_id', widget.ids[index])
        .eq('user_id', db.auth.currentUser!.id);
    return {for (final r in rows) '${r['section_id']}': '${r['body']}'};
  }

  @override
  void initState() {
    super.initState();
    notes = load();
  }

  void move(int i) {
    setState(() {
      index = i;
      notes = load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.songs[index];
    return Scaffold(
      appBar: AppBar(
        title: Text('${index + 1} / ${widget.songs.length}'),
        actions: [
          IconButton(
            onPressed: () => setState(() {
              textSize = textSize >= 28 ? 16 : textSize + 4;
            }),
            icon: const Icon(Icons.format_size),
            tooltip: 'Change text size',
          ),
          IconButton(
            onPressed: () => setState(() => visible = !visible),
            icon: Icon(visible ? Icons.visibility : Icons.visibility_off),
            tooltip: 'Toggle my notes',
          ),
        ],
      ),
      body: FutureBuilder<Map<String, String>>(
        future: notes,
        builder: (context, n) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              '${s['title']}',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            Text(
              'Key: ${s['key'] ?? ''}  •  ${s['tempo'] ?? ''} BPM  •  ${s['time'] ?? ''}',
            ),
            const SizedBox(height: 16),
            if (n.hasError) const Text('Personal notes could not load.'),
            for (final raw in (s['sections'] as List? ?? []))
              Card(
                child: ListTile(
                  leading: Container(
                    width: 64,
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      defaults['${raw['type']}'] ?? '${raw['type']}',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(
                    '${raw['cue'] ?? ''}',
                    style: TextStyle(fontSize: textSize),
                  ),
                  subtitle:
                      visible &&
                          n.connectionState == ConnectionState.done &&
                          n.data?.containsKey(raw['section_id']) == true
                      ? Text(
                          n.data![raw['section_id']]!,
                          style: TextStyle(
                            color: Colors.purple,
                            fontSize: textSize - 2,
                          ),
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            TextButton(
              onPressed: index == 0 ? null : () => move(index - 1),
              child: const Text('Previous song'),
            ),
            FilledButton(
              onPressed: index + 1 == widget.songs.length
                  ? null
                  : () => move(index + 1),
              child: const Text('Next song'),
            ),
          ],
        ),
      ),
    );
  }
}
