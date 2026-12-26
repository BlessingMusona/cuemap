import 'dart:convert';

import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:printing/printing.dart';

import 'main.dart' show CueMap, defaults, newSong;
import 'service_plan.dart';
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
  bool _mobileDetails = true;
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
    _mobileDetails = _id == null;
    _revision = widget.row?['revision'];
    _library = _index(widget.songs);
  }

  @override
  void dispose() {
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
    if (!widget.editable || _busy || !mounted) return;
    setState(() {
      update();
      if (!_dirty) _saveError = null;
    });
  }

  Future<bool> _save() async {
    if (_busy || !widget.editable) return false;
    final plan = _plan;
    if (plan.name.isEmpty) {
      _message('Enter a service name first.');
      return false;
    }
    if (_id != null && !_dirty) return true;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { _saving = true; _saveError = null; });
    try {
      final values = plan.toValues();
      final Map<String, dynamic> result;
      if (_id == null) {
        result = await db.from('setlists')
            .insert({...values, 'team_id': widget.teamId})
            .select('id,revision')
            .single();
      } else {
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
      _message('Service saved to team.');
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
    if (!mounted || _busy || _leaveDialog) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    _leaveDialog = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => CueDialog(
        title: const Text('Unsaved service changes'), icon: Icons.edit_note_rounded,
        content: const Text('Save your service to the team before leaving, or discard the unsaved changes.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'keep'), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Discard')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save and leave')),
        ],
      ),
    );
    _leaveDialog = false;
    if (!mounted || (choice != 'save' && choice != 'discard')) return;
    if (choice == 'save' && !await _save()) return;
    if (!mounted) return;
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
    try {
      await _freshLibrary();
      if (!mounted) return;
      final picked = await showDialog<List<String>>(
        context: context,
        builder: (_) => _SongPicker(library: _library, existing: _queue.ids),
      );
      if (picked != null && picked.isNotEmpty && mounted) {
        setState(() => _queue.append(picked));
      }
    } catch (e) {
      _message('Could not load the team song library: $e');
    } finally {
      if (mounted) setState(() => _working = false);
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

  Future<void> _openRoadmap(String id) async {
    if (_busy) return;
    setState(() => _working = true);
    try {
      final row = await db.from('roadmaps')
          .select('id,data')
          .eq('id', id)
          .eq('team_id', widget.teamId)
          .single();
      final data = {...newSong(), ...roadmapData(row)};
      final prefs = await SharedPreferences.getInstance();
      final userId = db.auth.currentUser?.id;
      if (!mounted) return;
      if (userId == null) throw StateError('Your session has expired.');
      setState(() => _library[id] = data);
      // Read-only shared roadmap, with the existing personal-note feature.
      // Shared arrangement changes continue to happen in the team song library.
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => CueMap(
          prefs,
          userId: userId,
          sharedSong: data,
          roadmapId: id,
          sharedEditable: false,
        )),
      );
    } catch (e) {
      _message('Could not open the shared roadmap: $e');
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

  Widget _status() {
    final colors = Theme.of(context).colorScheme;
    final String text;
    final IconData icon;
    final Color color;
    if (!widget.editable) {
      text = 'View-only access'; icon = Icons.visibility_outlined; color = colors.onSurfaceVariant;
    } else if (_saving) {
      text = 'Saving service…'; icon = Icons.cloud_upload_outlined; color = colors.primary;
    } else if (_saveError != null) {
      text = 'Save failed • draft kept'; icon = Icons.error_outline; color = colors.error;
    } else if (_id == null || _dirty) {
      text = 'Unsaved service'; icon = Icons.edit_outlined; color = colors.tertiary;
    } else {
      text = 'Saved to team'; icon = Icons.cloud_done_outlined; color = colors.primary;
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
          TextButton(onPressed: _busy ? null : _copyOrder, child: const Text('Copy order')),
      ]),
    );
  }

  Widget _overview() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final plan = _plan;
    final missing = plan.songIds.where((id) => !_library.containsKey(id)).length;
    final uniqueKeys = plan.songIds.map((id) => (_song(id)['key'] ?? '').toString().trim())
        .where((key) => key.isNotEmpty).toSet();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Service details', style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            if (widget.editable)
              TextField(
                controller: _name,
                enabled: !_busy,
                onChanged: (_) => _changed(() {}),
                decoration: const InputDecoration(labelText: 'Service name', hintText: 'Sunday worship'),
              )
            else Text(plan.name.isEmpty ? 'Untitled service' : plan.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (widget.editable)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
                onPressed: _busy ? null : _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(MaterialLocalizations.of(context).formatFullDate(_date)),
              )
            else Row(children: [
              const Icon(Icons.calendar_today_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(MaterialLocalizations.of(context).formatFullDate(_date))),
            ]),
            const Divider(height: 30),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _metric(Icons.music_note, '${plan.songIds.length}', 'Songs'),
                _metric(Icons.library_music_outlined, '${plan.songIds.toSet().length}', 'Unique'),
              ],
            ),
            if (uniqueKeys.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Keys in this service', style: theme.textTheme.labelMedium),
              const SizedBox(height: 6),
              Wrap(spacing: 5, runSpacing: 5, children: [
                for (final key in uniqueKeys)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
                    child: Text(key, style: theme.textTheme.labelMedium),
                  ),
              ]),
            ],
            if (missing > 0) ...[
              const SizedBox(height: 10),
              Text('$missing unavailable ${missing == 1 ? "song" : "songs"} in this order.', style: TextStyle(color: colors.error)),
            ],
            const Divider(height: 30),
            Text('Planning', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            if (_id != null) ...[
              OutlinedButton.icon(
                onPressed: _busy || _dirty ? null : () async {
                  await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ServiceSchedulingPage(teamId: widget.teamId, serviceId: _id!),
                  ));
                },
                icon: const Icon(Icons.groups_outlined),
                label: const Text('Team schedule'),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: _busy || _id == null || _dirty ? null : _openServiceFlow,
              icon: const Icon(Icons.view_agenda_outlined),
              label: const Text('Service flow & run sheet'),
            ),
            if (_id == null || _dirty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Text('Save the service to plan its full flow.', style: theme.textTheme.bodySmall),
              ),
            const Divider(height: 30),
            Text('Live worship', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy || _dirty || _id == null ? null : _openConnectedLive,
              icon: const Icon(Icons.sensors),
              label: const Text('Connected live session'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy || plan.songIds.isEmpty ? null : _live,
              icon: const Icon(Icons.play_arrow),
              label: Text(_dirty || _id == null ? 'Preview live mode' : 'Independent live mode'),
            ),
            const Divider(height: 30),
            Text('Share & export', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _export,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(_dirty || _id == null ? 'Export draft packet' : 'Export service packet'),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _copyOrder,
              icon: const Icon(Icons.content_copy),
              label: const Text('Copy song order'),
            ),
            if (widget.editable && _id != null) ...[
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: _busy || _dirty ? null : _duplicate,
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Duplicate service'),
              ),
              const SizedBox(height: 5),
              Text(
                _dirty ? 'Save changes before duplicating.' : 'Creates an unsaved copy for next week.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metric(IconData icon, String value, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 20, color: colors.primary),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ]),
      ]),
    );
  }

  Widget _songRow(ServiceSongEntry entry, int index) {
    final song = _song(entry.roadmapId);
    final unavailable = !_library.containsKey(entry.roadmapId);
    final details = songMetadata(song);
    final colors = Theme.of(context).colorScheme;
    final sections = (song['sections'] as List?)?.length ?? 0;
    return Card(
      key: ValueKey(entry.token),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: _busy || unavailable ? null : () => _openRoadmap(entry.roadmapId),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
                child: Row(children: [
                  Container(
                    width: 36,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(8)),
                    child: Text('${index + 1}', style: TextStyle(color: colors.onPrimaryContainer, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(songTitle(song), style: Theme.of(context).textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (details.isNotEmpty) Text(details, style: Theme.of(context).textTheme.bodySmall),
                      Text(unavailable ? 'Unavailable in team library' : '$sections ${sections == 1 ? "section" : "sections"}', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: unavailable ? colors.error : colors.onSurfaceVariant)),
                    ],
                  )),
                  if (!widget.editable && !unavailable) const Icon(Icons.chevron_right),
                ]),
              ),
            ),
          ),
          if (widget.editable) ...[
            IconButton(
              tooltip: 'Remove song from service',
              onPressed: _busy ? null : () => _remove(entry),
              icon: const Icon(Icons.remove_circle_outline),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 44),
              padding: const EdgeInsets.all(6),
            ),
            ReorderableDragStartListener(
              index: index,
              enabled: !_busy,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                child: Icon(Icons.drag_handle),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _order() {
    final entries = _queue.entries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text('Song order', style: Theme.of(context).textTheme.titleLarge),
            if (widget.editable)
              FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: const Text('Add songs')),
          ],
        ),
        const SizedBox(height: 6),
        if (entries.isNotEmpty)
          Text(
            widget.editable ? 'Tap a song to open its roadmap. Drag to reorder.' : 'Tap a song to open its roadmap.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Card(child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(children: [
              Icon(Icons.queue_music, size: 40, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(widget.editable ? 'Add songs from the team library to build this service.' : 'No songs have been added to this service.', textAlign: TextAlign.center),
            ]),
          ))
        else if (widget.editable)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: entries.length,
            onReorder: (from, to) => _changed(() => _queue.reorder(from, to)),
            itemBuilder: (ctx, i) => _songRow(entries[i], i),
          )
        else
          for (var i = 0; i < entries.length; i++) _songRow(entries[i], i),
      ],
    );
  }

  Widget _workspace() => LayoutBuilder(builder: (context, box) {
    final wide = box.maxWidth >= 840;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: wide
            ? Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 320, child: ListView(children: [_overview()])),
                    const SizedBox(width: 18),
                    Expanded(child: ListView(children: [_order()])),
                  ],
                ),
              )
            : Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Details'), icon: Icon(Icons.event_note_outlined)),
                      ButtonSegment(value: false, label: Text('Setlist'), icon: Icon(Icons.queue_music)),
                    ],
                    selected: {_mobileDetails},
                    onSelectionChanged: (v) => setState(() => _mobileDetails = v.first),
                  )),
                Expanded(child: ListView(
                  key: ValueKey(_mobileDetails),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [_mobileDetails ? _overview() : _order()],
                )),
              ]),
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _leave),
        title: Text(_id == null ? 'New service' : (_plan.name.trim().isEmpty ? 'Service plan' : _plan.name), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.editable)
            TextButton(
              onPressed: _busy || (_id != null && !_dirty) ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save to team'),
            ),
        ],
      ),
      body: Column(
        children: [
          _status(),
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
          Expanded(child: AbsorbPointer(absorbing: _busy, child: _workspace())),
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
