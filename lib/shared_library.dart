import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart' show CueMap, newSong;
import 'cuemap_design.dart';

class SharedLibrary extends StatefulWidget {
  final String teamId;
  final bool editable;
  const SharedLibrary({
    super.key,
    required this.teamId,
    required this.editable,
  });
  @override
  State<SharedLibrary> createState() => _SharedLibraryState();
}

class _SharedLibraryState extends State<SharedLibrary> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> rows;
  String search = '';
  bool grid = false;
  bool reverse = false;
  Future<List<Map<String, dynamic>>> load() async => await db
      .from('roadmaps')
      .select('id,data,revision')
      .eq('team_id', widget.teamId);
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

  Map<String, dynamic> song(Map<String, dynamic> row) => {
    ...newSong(),
    ...Map<String, dynamic>.from(row['data'] as Map),
  };
  Future<void> open([Map<String, dynamic>? row, bool duplicate = false]) async {
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || db.auth.currentUser?.id != userId) return;
    final data = row == null
        ? newSong()
        : Map<String, dynamic>.from(jsonDecode(jsonEncode(song(row))) as Map);
    if (duplicate) data['title'] = '${data['title']} (copy)';
    String? roadmapId = row != null && !duplicate ? row['id'].toString() : null;

    dynamic revision = row != null && !duplicate ? row['revision'] : null;

    bool saving = false;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CueMap(
          prefs,
          userId: userId,
          sharedSong: data,
          roadmapId: roadmapId,
          sharedEditable: widget.editable,
          onSharedSave: (value) async {
            if (!widget.editable || db.auth.currentUser?.id != userId) {
              throw StateError('Your session or editing access has changed.');
            }

            if (saving) {
              throw StateError('A save is already in progress.');
            }

            saving = true;

            try {
              if (roadmapId != null) {
                if (revision == null) throw StateError('Roadmap revision unavailable. Reopen the arrangement.');
                final changed = await db
                    .from('roadmaps')
                    .update({'data': value})
                    .eq('id', roadmapId!)
                    .eq('team_id', widget.teamId)
                    .eq('revision', revision)
                    .select('id,revision');

                if (changed.isEmpty) {
                  throw StateError(
                    'This roadmap changed or access was removed. '
                    'Copy your cues before reopening the latest version.',
                  );
                }

                revision = changed.first['revision'];
              } else {
                final created = await db
                    .from('roadmaps')
                    .insert({'team_id': widget.teamId, 'data': value})
                    .select('id,revision')
                    .single();

                roadmapId = created['id'].toString();
                revision = created['revision'];
              }

              return roadmapId!;
            } finally {
              saving = false;
            }
          },
        ),
      ),
    );
    refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Team song library'),
      actions: [
        IconButton(
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh songs',
        ),
      ],
    ),
    body: FutureBuilder<List<Map<String, dynamic>>>(
          future: rows,
          builder: (context, s) {
            if (s.hasError) return Center(child: Text('${s.error}'));
            if (!s.hasData)
              return const CueMapLoading(label: 'Loading song library…');
            final items = s.data!.where((r) {
              final d = song(r);
              return '${d['title']} ${d['artist']} ${d['key']}'
                  .toLowerCase()
                  .contains(search.toLowerCase());
            }).toList();
            items.sort(
              (a, b) => '${song(a)['title']}'.toLowerCase().compareTo(
                '${song(b)['title']}'.toLowerCase(),
              ),
            );
            if (reverse) {
              final ordered = items.reversed.toList();
              items
                ..clear()
                ..addAll(ordered);
            }
            return WorkspacePage(maxWidth: 1350, children: [
                WorkspaceHeading('Song library', large: true,
                  subtitle: '${items.length} ${items.length == 1 ? 'arrangement' : 'arrangements'}${widget.editable ? '' : ' · View-only access'}',
                  action: widget.editable ? FilledButton.icon(onPressed: () => open(),
                    icon: const Icon(Icons.add), label: const Text('New song')) : null),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setState(() => grid = !grid),
                      icon: Icon(grid ? Icons.view_list : Icons.grid_view),
                      label: Text(grid ? 'List' : 'Grid'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => reverse = !reverse),
                      icon: const Icon(Icons.sort_by_alpha),
                      label: Text(reverse ? 'Z–A' : 'A–Z'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => setState(() => search = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Search title, artist or key',
                  ),
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No matching songs.'),
                  ),
                if (grid)
                  LayoutBuilder(
                    builder: (context, box) => Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final r in items)
                          SizedBox(
                            width: box.maxWidth >= 960 ? (box.maxWidth - 24) / 3
                                : box.maxWidth >= 560 ? (box.maxWidth - 12) / 2 : box.maxWidth,
                            child: Card(
                              child: InkWell(
                                onTap: () => open(r),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            child: Text('${song(r)['key']}'),
                                          ),
                                          const Spacer(),
                                          if (widget.editable)
                                            IconButton(
                                              onPressed: () => open(r, true),
                                              icon: const Icon(Icons.copy),
                                              tooltip: 'Duplicate song',
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        '${song(r)['title']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                      Text('${song(r)['artist']}'),
                                      const SizedBox(height: 8),
                                      Text('${song(r)['tempo']} BPM'),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (!grid && items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  WorkspacePanel(padding: const EdgeInsets.all(4), child: Column(children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
                      _songRow(items[i]),
                    ],
                  ])),
                ],
              ]);
          },
        ),
  );

  Widget _songRow(Map<String, dynamic> r) {
    final data = song(r);
    final colors = Theme.of(context).colorScheme;
    final key = '${data['key'] ?? ''}'.trim();
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: Container(width: 42, height: 42, alignment: Alignment.center,
        decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(9)),
        child: key.isEmpty ? Icon(Icons.music_note_outlined, color: colors.onPrimaryContainer)
          : Text(key, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onPrimaryContainer, fontWeight: FontWeight.w700))),
      title: Text('${data['title']}', style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text('${data['artist']} · ${data['tempo']} BPM · Rev ${r['revision']}'),
      onTap: () => open(r),
      trailing: widget.editable
        ? IconButton(onPressed: () => open(r, true), icon: const Icon(Icons.copy_outlined), tooltip: 'Duplicate song')
        : const Icon(Icons.chevron_right),
    );
  }
}
