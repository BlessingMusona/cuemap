import 'dart:convert';

import 'package:flutter/material.dart';

import 'cue_dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart' show defaults;
import 'live_session.dart';
import 'live_sync_data.dart';
import 'live_worship.dart';

class LiveSyncLobby extends StatefulWidget {
  const LiveSyncLobby({super.key, required this.teamId, required this.serviceId});
  final String teamId;
  final String serviceId;
  @override
  State<LiveSyncLobby> createState() => _LiveSyncLobbyState();
}

class _LiveSyncLobbyState extends State<LiveSyncLobby> {
  final db = Supabase.instance.client;
  static const timeout = Duration(seconds: 10);
  late final String? uid;
  LiveCursor? _cursor;
  bool _canControl = false;
  bool _busy = true;
  String? _error;
  DateTime? _lastChecked;

  @override
  void initState() {
    super.initState();
    uid = db.auth.currentUser?.id;
    _refresh();
  }

  void _checkUser() {
    if (uid == null || db.auth.currentUser?.id != uid) {
      throw StateError('Your account session changed. Sign in again.');
    }
  }

  Future<LiveCursor?> _read() async {
    final row = await db.from('cuemap_live_sessions').select()
        .eq('service_id', widget.serviceId).eq('team_id', widget.teamId)
        .maybeSingle().timeout(timeout);
    _checkUser();
    return row == null ? null : LiveCursor.fromMap(row);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() { _busy = true; _error = null; });
    try {
      _checkUser();
      final service = await db.from('setlists').select('id')
          .eq('id', widget.serviceId).eq('team_id', widget.teamId)
          .maybeSingle().timeout(timeout);
      if (service == null) throw StateError('Service access is unavailable.');
      final cursor = await _read();
      final allowed = await db.rpc('cuemap_live_can_control',
        params: {'p_service': widget.serviceId}).timeout(timeout);
      _checkUser();
      if (mounted) setState(() {
        _cursor = cursor;
        _canControl = allowed == true;
        _lastChecked = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() {
        _cursor = null; _canControl = false;
        _error = 'Could not load the live session. Verify the Phase 17 SQL is installed and try again.\n$e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String detail, String action) async =>
    await showDialog<bool>(context: context, builder: (ctx) => CueDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    )) == true;

  Future<void> _action(String command, {LiveCursor? expected}) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      _checkUser();
      await db.rpc(command, params: {
        'p_service': widget.serviceId,
        if (expected != null) 'p_session': expected.sessionId,
        if (expected != null) 'p_revision': expected.revision,
      }).timeout(timeout);
      await _refresh();
    } catch (e) {
      if (mounted) setState(() {
        _error = 'The action was not confirmed. Refresh before trying again.\n$e';
        _busy = false;
      });
    }
  }

  Future<void> _takeControl() async {
    final expected = _cursor;
    if (expected == null || !_canControl || !expected.active) return;
    if (await _confirm('Take live control?',
      'The current leader will stop broadcasting. Your next actions can direct everyone who is following this session.',
      'Take control') && mounted) {
      await _action('cuemap_take_live_control', expected: expected);
    }
  }

  Future<void> _end() async {
    final expected = _cursor;
    if (expected == null || !_canControl || expected.controllerId != uid || !expected.active) return;
    if (await _confirm('End the live session?',
      'All followers will return to independent navigation. Their saved roadmaps and personal notes will not be changed.',
      'End session') && mounted) {
      await _action('cuemap_end_live_session', expected: expected);
    }
  }

  Future<void> _join({required bool leading}) async {
    if (_busy) return;
    final expected = _cursor;
    if (expected == null || !expected.active) return;
    setState(() { _busy = true; _error = null; });
    try {
      _checkUser();
      final row = await db.from('cuemap_live_snapshots').select('session_id,service_name,songs')
        .eq('service_id', widget.serviceId).eq('team_id', widget.teamId)
        .eq('session_id', expected.sessionId).single().timeout(timeout);
      final snapshot = SharedLiveSnapshot.fromMap(row);
      final prefs = await SharedPreferences.getInstance();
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
      } catch (_) { /* Keep defaults for invalid settings. */ }
      final cursor = await _read();
      if (cursor == null || !cursor.active || cursor.sessionId != snapshot.sessionId ||
          !cursor.isValidFor(LiveSession(snapshot.songs))) {
        throw StateError('The session changed. Refresh and join again.');
      }
      if (leading) {
        final allowed = await db.rpc('cuemap_live_can_control',
          params: {'p_service': widget.serviceId}).timeout(timeout);
        if (cursor.controllerId != uid || allowed != true) {
          throw StateError('Live control has changed. Refresh the lobby.');
        }
      }
      _checkUser();
      if (!mounted) return;
      Future<Map<String, String>> loadMyNotes(String roadmapId) async {
        _checkUser();
        final notes = await db.from('personal_notes').select('section_id,body')
          .eq('roadmap_id', roadmapId).eq('user_id', uid!).timeout(timeout);
        _checkUser();
        return {for (final row in notes) '${row['section_id']}': '${row['body']}'};
      }
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveWorshipPage(
        serviceName: snapshot.name,
        songs: snapshot.songs,
        abbreviations: abbreviations,
        loadNotes: loadMyNotes,
        sessionValid: db.auth.onAuthStateChange.map((event) => event.session?.user.id == uid),
        sharedSession: LiveSyncSpec(
          teamId: widget.teamId, serviceId: widget.serviceId, userId: uid!,
          initialCursor: cursor, initialLeading: leading,
        ),
      )));
      await _refresh();
    } catch (e) {
      if (mounted) setState(() { _error = 'Could not join. Refresh and try again.\n$e'; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cursor = _cursor;
    final active = cursor?.active == true;
    final controller = active && cursor?.controllerId == uid && _canControl;
    final allowed = !_busy && _error == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Connected live worship'), actions: [
        IconButton(onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh), tooltip: 'Refresh session'),
      ]),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(padding: const EdgeInsets.all(24), children: [
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Card(child: Padding(padding: const EdgeInsets.all(24), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(active ? Icons.sensors : Icons.sensors_off,
                size: 38, color: active ? colors.primary : colors.onSurfaceVariant),
              const SizedBox(height: 16),
              Text(active ? 'Live session in progress' : 'No active live session',
                style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(active
                ? (controller ? 'You have live control.' : 'Join to follow the shared song and cue.')
                : 'A worship leader, music director or team admin can start a session.',
                style: theme.textTheme.bodyLarge),
              if (active && cursor != null) ...[
                const SizedBox(height: 12),
                Text('Song ${cursor.songIndex + 1}${cursor.cueIndex >= 0 ? ' · Cue ${cursor.cueIndex + 1}' : ''}'),
                const SizedBox(height: 8),
                Text(controller ? 'Broadcast control · You'
                    : cursor.controllerId == null ? 'No controller assigned'
                    : 'Broadcast control · Another team member',
                  style: theme.textTheme.titleSmall),
                Text(controller ? 'Join without broadcasting if you only want to read cues.'
                    : _canControl ? 'Take control only when the team is ready for a handover.'
                    : 'You can follow or navigate independently on your device.',
                  style: theme.textTheme.bodySmall),
              ],
              if (_lastChecked != null && _error == null) ...[
                const SizedBox(height: 8),
                Text('Last checked ${TimeOfDay.fromDateTime(_lastChecked!).format(context)}',
                  style: theme.textTheme.bodySmall),
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: colors.error)),
                const SizedBox(height: 8),
                OutlinedButton.icon(onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh), label: const Text('Retry')),
              ],
              const SizedBox(height: 20),
              if (!active && _canControl)
                FilledButton.icon(
                  onPressed: allowed ? () => _action('cuemap_start_live_session') : null,
                  icon: const Icon(Icons.play_arrow), label: const Text('Start live session')),
              if (active) ...[
                FilledButton.icon(
                  onPressed: allowed ? () => _join(leading: controller) : null,
                  icon: Icon(controller ? Icons.settings_remote : Icons.sensors),
                  label: Text(controller ? 'Enter leader controls' : 'Join and follow')),
                if (controller) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: allowed ? () => _join(leading: false) : null,
                    icon: const Icon(Icons.visibility_outlined), label: const Text('Join without broadcasting')),
                  const SizedBox(height: 8),
                  TextButton.icon(onPressed: allowed ? _end : null, icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text('End live session')),
                ] else if (_canControl) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: allowed ? _takeControl : null,
                    icon: const Icon(Icons.swap_horiz), label: const Text('Take live control')),
                ],
              ],
            ],
          ))),
          const SizedBox(height: 14),
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('How it works', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              const Text('• The session uses a fixed copy of the saved song order and shared cues.'),
              const SizedBox(height: 6),
              const Text('• Followers can switch to independent navigation anytime.'),
              const SizedBox(height: 6),
              const Text('• Use the full-screen focus button in live mode for current and next cues, quick section jumps, and your own notes.'),
              const SizedBox(height: 6),
              const Text('• Personal notes stay separate. A lost connection never queues cue changes.'),
              const SizedBox(height: 6),
              const Text('• Return here to transfer or end control. Leaving the screen does not end the service.'),
            ],
          ))),
        ]),
      )),
    );
  }
}
