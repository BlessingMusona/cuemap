import 'dart:convert';
import 'cloud_autosave.dart';

import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:printing/printing.dart';

import 'main.dart' show CueMap, defaults, newSong;
import 'service_plan.dart';
import 'service_phone_layout.dart';
import 'cuemap_design.dart';
import 'service_packet.dart';
import 'live_session.dart';
import 'live_worship.dart';
import 'live_sync_lobby.dart';
import 'scheduling.dart';
import 'service_flow.dart';

Future<List<Map<String, dynamic>>> _teamSongs(String teamId) async =>
    await Supabase.instance.client
        .from('roadmaps')
        .select('id,data')
        .eq('team_id', teamId);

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
    final songs = await _teamSongs(teamId);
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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

Future<void> createTeamService(BuildContext context, String teamId) async {
  try {
    final songs = await _teamSongs(teamId);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _SetlistEditor(teamId: teamId, editable: true, row: null, songs: songs),
    ));
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
  }
}

class TeamSetlists extends StatefulWidget {
  final String teamId;
  final bool editable;
  final bool initialCalendar;
  const TeamSetlists({super.key, required this.teamId, required this.editable, this.initialCalendar = false});
  @override
  State<TeamSetlists> createState() => _TeamSetlistsState();
}

class _TeamSetlistsState extends State<TeamSetlists> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> rows;
  ServiceScope scope = ServiceScope.upcoming;
  String search = '';
  final _searchController = TextEditingController();
  bool calendar = false;
  bool opening = false;
  late DateTime month;
  DateTime? selectedDay;

  Future<List<Map<String, dynamic>>> load() async => await db
      .from('setlists')
      .select('id,name,service_date,song_ids,revision')
      .eq('team_id', widget.teamId)
      .order('service_date', ascending: true);

  @override
  void initState() {
    super.initState();
    month = monthStart(DateTime.now());
    calendar = widget.initialCalendar;
    rows = load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() { rows = load(); });
  }

  Future<void> open([Map<String, dynamic>? row]) async {
    if (opening || (row == null && !widget.editable)) return;
    setState(() => opening = true);
    try {
      if (row != null) {
        await openTeamService(context, widget.teamId, row['id'].toString(), widget.editable);
      } else {
        final songs = await _teamSongs(widget.teamId);
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _SetlistEditor(
              teamId: widget.teamId,
              editable: true,
              row: null,
              songs: songs,
              initialDate: calendar
                  ? (selectedDay ?? (month == monthStart(DateTime.now()) ? calendarDay(DateTime.now()) : month))
                  : null,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          opening = false;
          rows = load();
        });
      }
    }
  }

  Widget serviceCard(Map<String, dynamic> row, DateTime today) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    final date = parseServiceDate(row['service_date']);
    final count = serviceSongIds(row).length;
    final local = MaterialLocalizations.of(context);
    final isPast = date?.isBefore(today) ?? false;
    final dayText = date == null ? 'Date unavailable' : local.formatFullDate(date);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: opening ? null : () => open(row),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 58,
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
                decoration: BoxDecoration(
                  color: isPast ? colors.surfaceContainerHighest : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(children: [
                  Text(
                    date == null ? '—' : date.day.toString(),
                    style: theme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: isPast ? colors.onSurface : colors.onPrimaryContainer),
                  ),
                  Text(
                    date == null ? '' : _months[date.month - 1],
                    style: theme.labelSmall,
                  ),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text((row['name'] ?? 'Untitled service').toString(), style: theme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(dayText, style: theme.bodySmall),
                  const SizedBox(height: 5),
                  Row(children: [
                    Icon(Icons.library_music_outlined, size: 15, color: colors.primary),
                    const SizedBox(width: 5),
                    Expanded(child: Text('$count ${count == 1 ? "song" : "songs"}', style: theme.bodySmall)),
                  ]),
                ],
              )),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  Widget monthCard(List<Map<String, dynamic>> rows, DateTime today) {
    final local = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final counts = <String, int>{};
    for (final r in rows) {
      final date = parseServiceDate(r['service_date']);
      if (date == null) continue;
      final key = serviceDateKey(date);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final days = calendarCells(month);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => setState(() { month = monthStart(month, -1); selectedDay = null; }),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(child: Text(local.formatMonthYear(month), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium)),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => setState(() { month = monthStart(month, 1); selectedDay = null; }),
                icon: const Icon(Icons.chevron_right),
              ),
            ]),
            Row(children: [
              for (final day in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(child: Center(child: Text(day, style: Theme.of(context).textTheme.labelMedium))),
            ]),
            const SizedBox(height: 8),
            for (var week = 0; week < 6; week++)
              Row(children: [
                for (var weekday = 0; weekday < 7; weekday++)
                  Expanded(child: Builder(builder: (ctx) {
                    final day = days[week * 7 + weekday];
                    final inMonth = day.month == month.month;
                    final chosen = day == selectedDay;
                    final count = counts[serviceDateKey(day)] ?? 0;
                    return Tooltip(
                      message: '${local.formatFullDate(day)} • $count ${count == 1 ? "service" : "services"}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() {
                          if (!inMonth) month = monthStart(day);
                          selectedDay = chosen ? null : day;
                        }),
                        child: Container(
                          height: 48,
                          margin: const EdgeInsets.all(1),
                          decoration: BoxDecoration(
                            color: chosen ? colors.primaryContainer : null,
                            borderRadius: BorderRadius.circular(8),
                            border: day == today ? Border.all(color: colors.primary) : null,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('${day.day}', style: TextStyle(
                                fontWeight: chosen || count > 0 ? FontWeight.w700 : FontWeight.normal,
                                color: chosen ? colors.onPrimaryContainer : inMonth ? colors.onSurface : colors.onSurfaceVariant,
                              )),
                              if (count > 0)
                                Container(
                                  width: 6, height: 6,
                                  decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
                                )
                              else const SizedBox(height: 6),
                            ],
                          ),
                        ),
                      ),
                    );
                  })),
              ]),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                TextButton(onPressed: () => setState(() { month = monthStart(today); selectedDay = null; }), child: const Text('This month')),
                if (selectedDay != null)
                  TextButton(onPressed: () => setState(() => selectedDay = null), child: const Text('Show entire month')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget emptyState(String message) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      child: Column(children: [
        Icon(Icons.event_available_outlined, size: 38, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center),
        if (widget.editable) ...[
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: opening ? null : () => open(), icon: const Icon(Icons.add), label: const Text('Plan a service')),
        ],
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Services'),
      actions: [
        IconButton(onPressed: opening ? null : refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh services'),
      ],
    ),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: rows,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Services could not load.'),
            TextButton(onPressed: refresh, child: const Text('Try again')),
          ],
        ));
        if (snapshot.connectionState != ConnectionState.done || !snapshot.hasData) {
          return const CueMapLoading(label: 'Loading services…');
        }
        final all = snapshot.data!;
        final today = calendarDay(DateTime.now());
        final upcoming = all.where((r) => serviceInScope(r, ServiceScope.upcoming, today)).length;
        final past = all.where((r) => serviceInScope(r, ServiceScope.past, today)).length;
        final matched = filterServices(all, query: search, scope: calendar ? ServiceScope.all : scope, today: today);
        final visible = calendar
            ? matched.where((row) {
                final day = parseServiceDate(row['service_date']);
                return day != null && (selectedDay == null ? day.year == month.year && day.month == month.month : day == selectedDay);
              }).toList()
            : matched;
        final local = MaterialLocalizations.of(context);
        final heading = calendar
            ? selectedDay == null ? local.formatMonthYear(month) : local.formatFullDate(selectedDay!)
            : switch(scope) {
                ServiceScope.upcoming => 'Upcoming services',
                ServiceScope.past => 'Past services',
                ServiceScope.all => 'All services',
              };
        final list = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(heading, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (visible.isEmpty) emptyState(search.trim().isNotEmpty ? 'No services match your search.' : 'No services in this view.'),
            for (final row in visible) serviceCard(row, today),
          ],
        );
        return WorkspacePage(maxWidth: 1360, children: [
                WorkspaceHeading('Service planner', large: true,
                  subtitle: '$upcoming upcoming · $past past',
                  action: widget.editable ? FilledButton.icon(onPressed: opening ? null : () => open(),
                    icon: const Icon(Icons.add), label: const Text('New service')) : null),
                if (opening) const LinearProgressIndicator(),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.view_agenda_outlined, size: 18),
                      label: const Text('List'),
                      selected: !calendar,
                      onSelected: (_) => setState(() => calendar = false),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.calendar_month_outlined, size: 18),
                      label: const Text('Calendar'),
                      selected: calendar,
                      onSelected: (_) => setState(() => calendar = true),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => search = value),
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search services', labelText: 'Service name or date'),
                ),
                const SizedBox(height: 12),
                if (!calendar)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in ServiceScope.values)
                        ChoiceChip(
                          label: Text(switch(item) { ServiceScope.upcoming => 'Upcoming', ServiceScope.past => 'Past', ServiceScope.all => 'All' }),
                          selected: scope == item,
                          onSelected: (_) => setState(() => scope = item),
                        ),
                    ],
                  ),
                const SizedBox(height: 14),
                if (calendar)
                  LayoutBuilder(builder: (ctx, box) {
                    final calendarWidget = monthCard(matched, today);
                    if (box.maxWidth >= 800) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 360, child: calendarWidget),
                          const SizedBox(width: 18),
                          Expanded(child: list),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [calendarWidget, const SizedBox(height: 14), list],
                    );
                  })
                else list,
              ]);
      },
    ),
  );
}

class _SetlistEditor extends StatefulWidget {
  final String teamId;
  final bool editable;
  final Map<String, dynamic>? row;
  final List<Map<String, dynamic>> songs;
  final ServicePlan? initialPlan;
  final DateTime? initialDate;

  const _SetlistEditor({
    required this.teamId,
    required this.editable,
    required this.row,
    required this.songs,
    this.initialPlan,
    this.initialDate,
  });

  @override
  State<_SetlistEditor> createState() => _SetlistEditorState();
}

class _SetlistEditorState extends State<_SetlistEditor> {
  final db = Supabase.instance.client;
  late final TextEditingController _name;
  late DateTime _date;
  late ServiceQueue _queue;
  late ServicePlan _baseline;
  late Map<String, Map<String, dynamic>> _library;
  String? _id;
  dynamic _revision;
  bool _saving = false;
  bool _working = false;
  bool _leaveDialog = false;
  bool _allowPop = false;
  bool _autoRequested = false;
  late final String? _sessionUser;
  late final CloudAutosave _cloudSave = CloudAutosave(
    needsSave: () => mounted && widget.editable &&
        (_dirty || _id == null) && _plan.name.isNotEmpty,
    write: _saveOnce,
  );
  String? _saveError;

  bool get _busy => _saving || _working;
  ServicePlan get _plan => ServicePlan(name: _name.text, date: _date, songIds: _queue.ids);
  bool get _dirty => widget.editable &&
      ((_id == null && widget.initialPlan != null) || !_plan.sameAs(_baseline));

  Map<String, Map<String, dynamic>> _index(List<Map<String, dynamic>> rows) =>
      {for (final row in rows) row['id'].toString(): roadmapData(row)};

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPlan ?? ServicePlan.fromRow(
      widget.row ?? const {},
      fallbackDate: widget.initialDate ?? DateTime.now(),
    );
    _name = TextEditingController(text: initial.name);
    _date = initial.date;
    _queue = ServiceQueue(initial.songIds);
    _baseline = initial;
    _id = widget.row?['id']?.toString();
    _sessionUser = db.auth.currentUser?.id;
    _revision = widget.row?['revision'];
    _library = _index(widget.songs);
  }

  @override
  void dispose() {
    _cloudSave.dispose();
    _name.dispose();
    super.dispose();
  }

  Map<String, dynamic> _song(String id) => _library[id] ??
      <String, dynamic>{'title': 'Unavailable song', 'sections': []};

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> _freshLibrary() async {
    final rows = await _teamSongs(widget.teamId);
    if (mounted) setState(() => _library = _index(rows));
  }

  void _changed(VoidCallback update) {
    if (!widget.editable || _working || !mounted) return;
    setState(() {
      update();
      if (!_dirty) _saveError = null;
    });
    _autoRequested = true;
    _cloudSave.schedule();
  }

  Future<bool> _save() async {
    if (!mounted || !widget.editable || _working) return false;
    if (_plan.name.isEmpty) {
      _message('Enter a service name first.');
      return false;
    }
    return _cloudSave.flush();
  }

  Future<bool> _saveOnce() async {
    if (!mounted || !widget.editable) return false;
    final plan = _plan;
    if (plan.name.isEmpty) {
      _message('Enter a service name first.');
      return false;
    }
    if (_id != null && !_dirty) return true;
    setState(() { _saving = true; _saveError = null; });
    try {
      if (_sessionUser == null || db.auth.currentUser?.id != _sessionUser) {
        throw StateError('Your session has changed.');
      }
      final values = plan.toValues();
      final Map<String, dynamic> result;
      if (_id == null) {
        result = await db.from('setlists')
            .insert({...values, 'team_id': widget.teamId})
            .select('id,revision')
            .single();
      } else {
        if (_revision == null) throw StateError('Service revision unavailable. Reopen the service.');
        final changed = await db.from('setlists')
            .update(values)
            .eq('id', _id!)
            .eq('team_id', widget.teamId)
            .eq('revision', _revision)
            .select('id,revision');
        if (changed.isEmpty) {
          throw StateError('This service changed or your access was removed. Copy your draft before reopening the latest version.');
        }
        result = changed.first;
      }
      if (!mounted) return false;
      setState(() {
        _id = result['id'].toString();
        _revision = result['revision'];
        _baseline = plan;
      });
      return true;
    } catch (e) {
      if (mounted) setState(() => _saveError = '$e');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyOrder() async {
    final plan = _plan;
    final lines = [
      plan.name.isEmpty ? 'Untitled service' : plan.name,
      serviceDateKey(plan.date),
      for (var i = 0; i < plan.songIds.length; i++)
        '${i + 1}. ${songTitle(_song(plan.songIds[i]))} — ${songMetadata(_song(plan.songIds[i]))}',
    ];
    try {
      await Clipboard.setData(ClipboardData(text: lines.join('\n')));
      _message('Service order copied.');
    } catch (e) {
      _message('Could not copy the service order.');
    }
  }

  Future<void> _leave() async {
    if (!mounted || _working || _leaveDialog) return;
    if (!_dirty && !_saving) {
      Navigator.of(context).pop();
      return;
    }
    _leaveDialog = true;
    try {
      if (_saveError == null && _plan.name.isNotEmpty && (_id != null || _autoRequested)) {
        if (await _save() && mounted && !_dirty) {
          _finishLeave();
          return;
        }
      }
      if (!mounted) return;
      _cloudSave.cancelPending();
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => CueDialog(
          title: const Text('Unsaved service changes'), icon: Icons.edit_note_rounded,
          content: const Text('Your draft is not saved to the cloud. Retry saving, keep editing, or discard only the unsaved changes.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'keep'), child: const Text('Keep editing')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Discard')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save and leave')),
          ],
        ),
      );
      if (!mounted || (choice != 'save' && choice != 'discard')) return;
      if (choice == 'save' && (!await _save() || _dirty)) return;
      if (mounted) _finishLeave();
    } finally {
      _leaveDialog = false;
    }
  }

  void _finishLeave() {
    _cloudSave.cancelPending();
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    });
  }

  Future<void> _pickDate() async {
    if (_busy || !widget.editable) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final first = DateTime(1900);
    final last = DateTime(2200, 12, 31);
    final initial = _date.isBefore(first) ? first : _date.isAfter(last) ? last : _date;
    final value = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (value != null) _changed(() => _date = calendarDay(value));
  }

  Future<void> _add() async {
    if (_busy || !widget.editable) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _working = true);
    var didAdd = false;
    try {
      await _freshLibrary();
      if (!mounted) return;
      final picked = await showDialog<List<String>>(
        context: context,
        builder: (_) => _SongPicker(library: _library, existing: _queue.ids),
      );
      if (picked != null && picked.isNotEmpty && mounted) {
        setState(() => _queue.append(picked));
        didAdd = true;
      }
    } catch (e) {
      _message('Could not load the team song library: $e');
    } finally {
      if (mounted) {
        setState(() => _working = false);
        if (didAdd) {
          _autoRequested = true;
          _cloudSave.schedule();
        }
      }
    }
  }

  Future<void> _remove(ServiceSongEntry entry) async {
    if (_busy || !widget.editable) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Remove from service?'), icon: Icons.remove_circle_outline, tone: CueDialogTone.danger,
        content: Text('${songTitle(_song(entry.roadmapId))} will remain in the team song library.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed == true) _changed(() => _queue.remove(entry.token));
  }

  Future<void> _openRoadmap(String id, {bool edit = false}) async {
    if (_busy || (edit && !widget.editable)) return;
    if (_dirty && _plan.name.isNotEmpty && !await _save()) return;
    if (!mounted || _busy) return;
    if (edit) {
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => CueDialog(
        title: const Text('Edit shared arrangement'),
        icon: Icons.edit_note,
        content: const Text('Changes save automatically to the shared team roadmap, including other services that use this arrangement.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Edit roadmap')),
        ],
      ));
      if (confirmed != true || !mounted || _busy) return;
    }
    setState(() => _working = true);
    try {
      final userId = db.auth.currentUser?.id;
      if (userId == null) throw StateError('Your session has expired.');
      final row = await db.from('roadmaps')
          .select('id,data,revision')
          .eq('id', id)
          .eq('team_id', widget.teamId)
          .single();
      final data = {...newSong(), ...roadmapData(row)};
      dynamic revision = row['revision'];
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      if (db.auth.currentUser?.id != userId) throw StateError('Your session changed.');
      if (edit && revision == null) throw StateError('Roadmap revision unavailable. Reopen the team library.');
      setState(() => _library[id] = data);
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CueMap(
          prefs,
          userId: userId,
          sharedSong: data,
          roadmapId: id,
          sharedEditable: edit && widget.editable,
          allowSharedEdit: widget.editable,
          onSharedSave: widget.editable ? (value) async {
            if (db.auth.currentUser?.id != userId) throw StateError('Your session changed.');
            if (revision == null) throw StateError('Roadmap revision unavailable. Reopen the arrangement.');
            // Optimistic revision guard, same as the existing team library.
            final changed = await db.from('roadmaps')
                .update({'data': value})
                .eq('id', id).eq('team_id', widget.teamId)
                .eq('revision', revision)
                .select('id,revision');
            if (changed.isEmpty) {
              throw StateError('This roadmap changed or access was removed. Copy your draft and reopen the latest arrangement.');
            }
            revision = changed.first['revision'];
            return id;
          } : null,
        )),
      );
      if (widget.editable && mounted) await _freshLibrary();
    } catch (e) {
      _message('Could not open or refresh the shared roadmap: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openPeople() async {
    if (_busy) return;
    if (_id == null || _dirty) {
      if (!widget.editable || !await _save() || _dirty) return;
    }
    final id = _id;
    if (id == null || !mounted || _busy) return;
    setState(() => _working = true);
    try {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ServiceSchedulingPage(
          teamId: widget.teamId, serviceId: id, fromSetlist: true),
      ));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openServiceFlow() async {
    if (_busy || _id == null || _dirty) return;
    setState(() => _working = true);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ServiceFlowPage(
          teamId: widget.teamId, serviceId: _id!, editable: widget.editable,
        )),
      );
      if (!mounted) return;
      // The flow can reorder canonical song IDs. Re-read this saved plan
      // instead of leaving a stale service order/revision in the parent.
      final row = await db.from('setlists').select()
          .eq('id', _id!).eq('team_id', widget.teamId).single();
      final songs = await _teamSongs(widget.teamId);
      if (!mounted) return;
      final latest = ServicePlan.fromRow(row, fallbackDate: _date);
      setState(() {
        _name.text = latest.name;
        _date = latest.date;
        _queue = ServiceQueue(latest.songIds);
        _baseline = latest;
        _revision = row['revision'];
        _library = _index(songs);
        _saveError = null;
      });
    } catch (e) {
      _message('Could not refresh the saved service: $e. Reopen it before continuing.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _duplicate() async {
    if (_busy || !widget.editable || _id == null || _dirty) return;
    setState(() => _working = true);
    try {
      final songs = await _teamSongs(widget.teamId);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => _SetlistEditor(
          teamId: widget.teamId,
          editable: true,
          row: null,
          songs: songs,
          initialPlan: _plan.duplicate(),
        )),
      );
    } catch (e) {
      _message('Could not duplicate this service: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    final plan = _plan;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _working = true);
    try {
      await _freshLibrary();
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      final abbreviations = <String, String>{...defaults};
      final uid = db.auth.currentUser?.id;
      if (uid != null) {
        try {
          final raw = prefs.getString('$uid:abbreviations');
          if (raw != null) {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              for (final entry in decoded.entries) {
                if (entry.key is String && entry.value is String) {
                  abbreviations[entry.key as String] = entry.value as String;
                }
              }
            }
          }
        } catch (_) { /* Use default abbreviations for invalid saved settings. */ }
      }
      final bytes = await buildServicePacket(
        plan: plan,
        songs: plan.songIds.map(_song).toList(),
        abbreviations: abbreviations,
      );
      if (!mounted) return;
      final safe = (plan.name.isEmpty ? 'service' : plan.name)
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
      await Printing.sharePdf(bytes: bytes, filename: '${serviceDateKey(plan.date)}-$safe.pdf');
    } catch (e) {
      _message('Could not export service packet: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openConnectedLive() async {
    if (_busy || _dirty || _id == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LiveSyncLobby(teamId: widget.teamId, serviceId: _id!),
    ));
  }

  Future<void> _live() async {
    if (_busy || _queue.ids.isEmpty) return;
    final ids = _queue.ids;
    final plan = _plan;
    final isDraft = _dirty || _id == null;
    setState(() => _working = true);
    try {
      final uid = db.auth.currentUser?.id;
      if (uid == null) throw StateError('Your session has expired.');
      await _freshLibrary();
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      if (db.auth.currentUser?.id != uid) throw StateError('Your session has changed.');
      final abbreviations = <String, String>{...defaults};
      try {
        final raw = prefs.getString('$uid:abbreviations');
        if (raw != null) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            for (final entry in decoded.entries) {
              if (entry.key is String && entry.value is String) {
                abbreviations[entry.key as String] = entry.value as String;
              }
            }
          }
        }
      } catch (_) { /* Use default abbreviations for invalid settings. */ }

      // Freeze the order and roadmap content at launch. The live navigator
      // changes only its own local state. It never writes to the team.
      final songs = [
        for (final id in ids)
          LiveSong.fromRoadmap(id, _song(id), available: _library.containsKey(id)),
      ];
      Future<Map<String, String>> loadMyNotes(String roadmapId) async {
        if (db.auth.currentUser?.id != uid) {
          throw StateError('Your session has changed.');
        }
        final notes = await db
            .from('personal_notes')
            .select('section_id,body')
            .eq('roadmap_id', roadmapId)
            .eq('user_id', uid);
        if (db.auth.currentUser?.id != uid) {
          throw StateError('Your session has changed.');
        }
        return {for (final row in notes) '${row['section_id']}': '${row['body']}'};
      }

      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LiveWorshipPage(
          serviceName: plan.name.isEmpty ? 'Untitled service' : plan.name,
          songs: songs,
          abbreviations: abbreviations,
          draft: isDraft,
          loadNotes: loadMyNotes,
          sessionValid: db.auth.onAuthStateChange.map((event) => event.session?.user.id == uid),
        )),
      );
    } catch (e) {
      _message('Could not prepare live worship mode: $e');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _status({bool compact = false}) {
    final colors = Theme.of(context).colorScheme;
    final String text;
    final IconData icon;
    final Color color;
    if (!widget.editable) {
      text = 'View-only access'; icon = Icons.visibility_outlined; color = colors.onSurfaceVariant;
    } else if (_saving) {
      text = 'Saving to cloud…'; icon = Icons.cloud_upload_outlined; color = colors.primary;
    } else if (_saveError != null) {
      text = 'Save failed • draft kept'; icon = Icons.error_outline; color = colors.error;
    } else if (_id == null || _dirty) {
      text = _plan.name.isEmpty ? 'Enter a service name to save' :
          _id == null && !_autoRequested ? 'New service • edit to autosave' : 'Changes pending • Autosave';
      icon = Icons.edit_outlined; color = colors.tertiary;
    } else {
      text = 'Saved to team'; icon = Icons.cloud_done_outlined; color = colors.primary;
    }
    if (compact && _saveError == null) {
      final muted = !_saving && !_dirty && _id != null ? colors.onSurfaceVariant : color;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: muted, size: 15),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: muted))),
        if (_working) ...[
          const SizedBox(width: 6),
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        ],
      ]);
    }
    if (compact && _saveError != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Icon(icon, size: 18, color: color),
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          TextButton(onPressed: _busy ? null : _save, child: const Text('Retry')),
          TextButton(onPressed: _busy ? null : _copyOrder, child: const Text('Copy order')),
        ]),
      );
    }
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
        if (_working) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        if (_saveError != null)
          TextButton(onPressed: _busy ? null : _save, child: const Text('Retry')),
        if (_saveError != null)
          TextButton(onPressed: _busy ? null : _copyOrder, child: const Text('Copy order')),
      ]),
    );
  }

  bool get _phone => MediaQuery.sizeOf(context).width < 600 &&
      !WorkspaceShellScope.hasDesktopSidebar(context);

  Future<void> _renameService() async {
    if (_busy || !widget.editable) return;
    var value = _name.text;
    final form = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Service name'),
        icon: Icons.edit_outlined,
        content: Form(key: form, child: TextFormField(
          initialValue: value,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Service name'),
          onChanged: (text) => value = text,
          validator: (text) => text == null || text.trim().isEmpty ? 'Enter a service name' : null,
          onFieldSubmitted: (text) {
            if (form.currentState!.validate()) Navigator.pop(ctx, text.trim());
          },
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, value.trim());
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (result != null && result != _name.text && mounted) {
      _changed(() => _name.text = result);
    }
  }

  Widget _serviceHeader() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final plan = _plan;
    final keys = plan.songIds.map((id) => (_song(id)['key'] ?? '').toString().trim())
        .where((key) => key.isNotEmpty).toSet();
    if (_phone) {
      return CompactServiceHeader(
        name: plan.name.isEmpty ? 'Untitled service' : plan.name,
        date: MaterialLocalizations.of(context).formatFullDate(_date),
        summary: [
          '${plan.songIds.length} ${plan.songIds.length == 1 ? 'song' : 'songs'}',
          if (keys.isNotEmpty) 'Keys ${keys.join(' · ')}',
          if (plan.songIds.any((id) => !_library.containsKey(id))) 'Unavailable songs',
        ].join(' · '),
        status: _saveError == null ? _status(compact: true) : null,
        onRename: widget.editable ? _renameService : null,
        onDate: widget.editable ? _pickDate : null,
        busy: _busy,
      );
    }
    final identity = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 62, height: 70,
        decoration: BoxDecoration(
          color: colors.primaryContainer, borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(MaterialLocalizations.of(context).formatMonthYear(_date).split(' ').first,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: colors.onPrimaryContainer)),
          Text('${_date.day}', style: theme.textTheme.headlineSmall?.copyWith(
            color: colors.onPrimaryContainer, fontWeight: FontWeight.w700)),
        ]),
      ),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.editable)
          TextField(
            controller: _name,
            enabled: !_working,
            onChanged: (_) => _changed(() {}),
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            decoration: const InputDecoration(
              labelText: 'Service name', hintText: 'Sunday worship', isDense: true,
            ),
          )
        else
          Text(plan.name.isEmpty ? 'Untitled service' : plan.name,
            style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
          onPressed: _busy || !widget.editable ? null : _pickDate,
          icon: const Icon(Icons.calendar_today_outlined, size: 16),
          label: Text(MaterialLocalizations.of(context).formatFullDate(_date)),
        ),
      ])),
    ]);
    final summary = Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.queue_music, size: 18, color: colors.primary),
        const SizedBox(width: 6),
        Text('${plan.songIds.length} ${plan.songIds.length == 1 ? 'song' : 'songs'}', style: theme.textTheme.labelLarge),
      ]),
      if (keys.isNotEmpty)
        Text('Keys: ${keys.join(' · ')}', style: theme.textTheme.bodySmall),
      if (plan.songIds.any((id) => !_library.containsKey(id)))
        Text('Some songs are unavailable', style: TextStyle(color: colors.error)),
    ]);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(builder: (context, box) {
          if (box.maxWidth >= 700) {
            return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              SizedBox(width: (box.maxWidth * .56).clamp(390.0, 570.0).toDouble(), child: identity),
              const SizedBox(width: 24),
              Expanded(child: Align(alignment: Alignment.centerRight, child: summary)),
            ]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            identity,
            const Divider(height: 20),
            summary,
          ]);
        }),
      ),
    );
  }

  Widget _tool(IconData icon, String title, VoidCallback? action) => ListTile(
    dense: true,
    visualDensity: const VisualDensity(vertical: -1),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    leading: Icon(icon, size: 20, color: action == null ? Theme.of(context).disabledColor : Theme.of(context).colorScheme.primary),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right, size: 18),
    onTap: action,
    enabled: action != null,
  );

  Widget _overview() {
    final theme = Theme.of(context);
    final plan = _plan;
    final tools = <Widget>[
        _tool(Icons.view_agenda_outlined, 'Service flow & run sheet',
          _busy || _id == null || _dirty ? null : _openServiceFlow),
        _tool(Icons.sensors, 'Connected live session',
          _busy || _dirty || _id == null ? null : _openConnectedLive),
        _tool(Icons.play_arrow_outlined, _dirty || _id == null ? 'Preview live mode' : 'Independent live mode',
          _busy || plan.songIds.isEmpty ? null : _live),
        const Divider(height: 12),
        _tool(Icons.picture_as_pdf_outlined, 'Export service packet', _busy ? null : _export),
        _tool(Icons.content_copy, 'Copy song order', _busy ? null : _copyOrder),
        if (widget.editable && _id != null)
          _tool(Icons.copy_all_outlined, 'Duplicate service', _busy || _dirty ? null : _duplicate),
        const SizedBox(height: 8),
    ];
    if (_phone) {
      return Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const PageStorageKey('phone-service-tools'),
          title: Text('Service tools', style: theme.textTheme.titleMedium),
          leading: const Icon(Icons.tune_rounded, size: 20),
          children: tools,
        ),
      );
    }
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
          child: Text('Service tools', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ...tools,
      ]),
    );
  }

  Widget _songRow(ServiceSongEntry entry, int index) {
    final song = _song(entry.roadmapId);
    final unavailable = !_library.containsKey(entry.roadmapId);
    final details = songMetadata(song);
    final colors = Theme.of(context).colorScheme;
    final sections = (song['sections'] as List?)?.length ?? 0;
    if (_phone) {
      return Material(
        key: ValueKey(entry.token),
        color: colors.surface,
        child: Column(children: [
          if (index > 0) const Divider(height: 1, indent: 12, endIndent: 12),
          CompactServiceSongRow(
            index: index,
            title: songTitle(song),
            metadata: details,
            sections: unavailable ? 'Unavailable in team library' : '$sections ${sections == 1 ? "section" : "sections"}',
            editable: widget.editable,
            busy: _busy,
            unavailable: unavailable,
            editKey: ValueKey('edit-roadmap-${entry.token}'),
            onOpen: () => _openRoadmap(entry.roadmapId),
            onEdit: () => _openRoadmap(entry.roadmapId, edit: true),
            onRemove: () => _remove(entry),
          ),
        ]),
      );
    }
    final info = InkWell(
      onTap: _busy || unavailable ? null : () => _openRoadmap(entry.roadmapId),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(children: [
          Container(
            width: 38, height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text('${index + 1}', style: TextStyle(color: colors.onSurfaceVariant, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(songTitle(song), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              maxLines: 2, overflow: TextOverflow.ellipsis),
            if (details.isNotEmpty) Text(details, style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(unavailable ? 'Unavailable in team library' : '$sections ${sections == 1 ? "section" : "sections"}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: unavailable ? colors.error : colors.onSurfaceVariant)),
          ])),
          if (!widget.editable && !unavailable) const Icon(Icons.chevron_right),
        ]),
      ),
    );
    final actions = Row(mainAxisSize: MainAxisSize.min, children: [
      if (!unavailable)
        TextButton.icon(
          key: ValueKey('edit-roadmap-${entry.token}'),
          onPressed: _busy ? null : () => _openRoadmap(entry.roadmapId, edit: true),
          icon: const Icon(Icons.edit_outlined, size: 17),
          label: const Text('Edit roadmap'),
        ),
      IconButton(tooltip: 'Remove from setlist',
        onPressed: _busy ? null : () => _remove(entry),
        icon: const Icon(Icons.remove_circle_outline, size: 20)),
      ReorderableDragStartListener(
        index: index, enabled: !_busy,
        child: const Tooltip(
          message: 'Drag to reorder',
          child: Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle, size: 20)),
        ),
      ),
    ]);
    return Card(
      key: ValueKey(entry.token),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: LayoutBuilder(builder: (context, box) {
          if (!widget.editable) return info;
          if (box.maxWidth >= 600) {
            return Row(children: [Expanded(child: info), actions]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            info,
            Align(alignment: Alignment.centerRight, child: actions),
          ]);
        }),
      ),
    );
  }

  Widget _order() {
    final entries = _queue.entries;
    final list = widget.editable
        ? ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: entries.length,
            onReorder: (from, to) => _changed(() => _queue.reorder(from, to)),
            itemBuilder: (ctx, i) => _songRow(entries[i], i),
          )
        : Column(children: [
            for (var i = 0; i < entries.length; i++) _songRow(entries[i], i),
          ]);
    final actions = Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      OutlinedButton.icon(
        key: const ValueKey('service-open-people'),
        onPressed: _busy || (_id == null && !widget.editable) ? null : _openPeople,
        icon: const Icon(Icons.groups_outlined, size: 18),
        label: const Text('People'),
      ),
      if (widget.editable)
        FilledButton.icon(
          style: _phone ? FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)) : null,
          onPressed: _busy ? null : _add,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add songs'),
        ),
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text('Setlist', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            actions,
          ],
        ),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(children: [
              Icon(Icons.queue_music, size: 40, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(widget.editable ? 'Add songs from the team library to build this service.' : 'No songs have been added to this service.', textAlign: TextAlign.center),
            ]),
          ))
        else if (_phone)
          Material(
            color: Theme.of(context).colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: list,
          )
        else
          list,
      ],
    );
  }

  Widget _workspace() => LayoutBuilder(builder: (context, box) {
    final wide = box.maxWidth >= 920;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1400),
        child: ListView(
          padding: EdgeInsets.fromLTRB(wide ? 24 : _phone ? 14 : 12, 16, wide ? 24 : _phone ? 14 : 12, 28),
          children: [
            _serviceHeader(),
            const SizedBox(height: 18),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _order()),
                const SizedBox(width: 18),
                SizedBox(width: 285, child: _overview()),
              ])
            else ...[
              _order(),
              const SizedBox(height: 18),
              _overview(),
            ],
          ],
        ),
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _leave),
        toolbarHeight: _phone ? 48 : null,
        title: Text(_id == null ? 'New service' : 'Service plan'),
        titleTextStyle: _phone ? Theme.of(context).textTheme.titleMedium : null,
        actions: [
          if (widget.editable && (_id == null || _dirty))
            TextButton(
              onPressed: _busy || _plan.name.isEmpty ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save now'),
            ),
        ],
      ),
      body: Column(
        children: [
          if (!_phone || _saveError != null) _status(compact: _phone),
          if (_saveError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                Expanded(child: Text(_saveError!, maxLines: 2, overflow: TextOverflow.ellipsis)),
                TextButton(onPressed: _busy ? null : () => showDialog<void>(
                  context: context,
                  builder: (ctx) => CueDialog(
                    title: const Text('Save failed'), icon: Icons.error_outline, tone: CueDialogTone.danger,
                    content: SingleChildScrollView(child: Text('$_saveError\n\nCopy your service order before leaving this page.')),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
                  ),
                ), child: const Text('Details')),
              ]),
            ),
          Expanded(child: AbsorbPointer(absorbing: _working, child: _workspace())),
        ],
      ),
    );
    return PopScope<Object?>(
      canPop: _allowPop || (!_busy && !_dirty),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: widget.editable
          ? CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyS, control: true): () { _save(); },
                const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () { _save(); },
              },
              child: Focus(autofocus: true, child: scaffold),
            )
          : scaffold,
    );
  }
}

class _SongPicker extends StatefulWidget {
  final Map<String, Map<String, dynamic>> library;
  final List<String> existing;
  const _SongPicker({required this.library, required this.existing});
  @override
  State<_SongPicker> createState() => _SongPickerState();
}

class _SongPickerState extends State<_SongPicker> {
  final selected = <String>[];
  String query = '';

  @override
  Widget build(BuildContext context) {
    final songs = widget.library.entries.where((entry) => matchesSong(entry.value, query)).toList()
      ..sort((a, b) => songTitle(a.value).toLowerCase().compareTo(songTitle(b.value).toLowerCase()));
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = (size.height - keyboard - 190).clamp(90.0, 470.0).toDouble();
    return CueDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      title: const Text('Add songs'), icon: Icons.library_music_outlined,
      content: SizedBox(
        width: 520,
        height: height,
        child: Column(children: [
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Title, artist, key, BPM'),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: songs.isEmpty
                ? Center(child: Text(widget.library.isEmpty ? 'The team library is empty.' : 'No matching songs.'))
                : ListView.builder(
                    itemCount: songs.length,
                    itemBuilder: (ctx, i) {
                      final row = songs[i];
                      final index = selected.indexOf(row.key);
                      final existing = widget.existing.where((id) => id == row.key).length;
                      final subtitle = songMetadata(row.value);
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(songTitle(row.value)),
                        subtitle: Text(
                          [if (subtitle.isNotEmpty) subtitle, if (existing > 0) 'In current order × $existing', if (index >= 0) 'Add position ${index + 1}'].join('\n'),
                        ),
                        value: index >= 0,
                        onChanged: (checked) => setState(() {
                          if (checked == true && index < 0) selected.add(row.key);
                          if (checked == false && index >= 0) selected.removeAt(index);
                        }),
                      );
                    },
                  ),
          ),
          if (height >= 165)
            Text('${selected.length} selected', style: Theme.of(context).textTheme.labelMedium),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: selected.isEmpty ? null : () => Navigator.pop(context, List<String>.of(selected)),
          child: Text('Add ${selected.length} ${selected.length == 1 ? "song" : "songs"}'),
        ),
      ],
    );
  }
}
