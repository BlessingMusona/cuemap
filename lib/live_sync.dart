import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'live_sync_data.dart';

/// Realtime events are wake-up signals, never the authority for navigation.
/// RLS-checked reads plus a periodic poll recover lost notifications.
class LiveSyncController extends ChangeNotifier {
  LiveSyncController(this.spec) : cursor = spec.initialCursor;

  final LiveSyncSpec spec;
  final _db = Supabase.instance.client;
  LiveCursor cursor;
  bool connected = true;
  bool writing = false;
  bool unavailable = false;
  bool ended = false;
  bool replaced = false;
  bool canControl = false;
  String? issue;
  /// Device-local time of the last successfully validated server response.
  /// Null until a fresh read/write succeeds; not a network heartbeat.
  DateTime? lastConfirmedAt;
  bool _disposed = false;
  bool _refreshing = false;
  bool _again = false;
  Timer? _poll;
  RealtimeChannel? _channel;
  static const _timeout = Duration(seconds: 8);

  bool get terminal => unavailable || ended || replaced;
  bool get isController => canControl && cursor.controllerId == spec.userId;
  bool get _sameUser => _db.auth.currentUser?.id == spec.userId;

  void start() {
    canControl = spec.initialLeading;
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    try {
      _channel = _db.channel('cuemap-live-${spec.serviceId}-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'cuemap_live_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'service_id',
            value: spec.serviceId,
          ),
          callback: (_) { refresh(); },
        ).subscribe();
    } catch (_) {
      // The periodic RLS-checked read remains available without Realtime.
    }
    refresh();
  }

  void _stopReads() {
    _poll?.cancel();
    _poll = null;
    final channel = _channel;
    _channel = null;
    if (channel != null) _db.removeChannel(channel);
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _loseAccess() {
    unavailable = true;
    connected = false;
    canControl = false;
    issue = 'Session access is no longer available.';
    _stopReads();
    _emit();
  }

  void _accept(LiveCursor next) {
    if (_disposed || terminal) return;
    if (!_sameUser) {
      _loseAccess();
      return;
    }
    if (next.sessionId != spec.initialCursor.sessionId) {
      replaced = true;
      connected = false;
      issue = 'A new session has started. Return to the lobby to join.';
      _stopReads();
    } else if (next.newerThan(cursor) || next.revision == cursor.revision) {
      cursor = next;
      if (!next.active) {
        ended = true;
        connected = false;
        issue = 'The live session has ended.';
        _stopReads();
      }
    }
  }

  Future<void> refresh() async {
    if (_disposed || terminal) return;
    if (_refreshing) {
      _again = true;
      return;
    }
    _refreshing = true;
    try {
      if (!_sameUser) { _loseAccess(); return; }
      final row = await _db.from('cuemap_live_sessions')
        .select().eq('service_id', spec.serviceId)
        .eq('team_id', spec.teamId).maybeSingle().timeout(_timeout);
      if (_disposed || terminal) return;
      if (!_sameUser || row == null) { _loseAccess(); return; }
      // Refresh leader authorization as well as membership.
      final allowed = await _db.rpc('cuemap_live_can_control',
        params: {'p_service': spec.serviceId}).timeout(_timeout);
      if (_disposed || terminal) return;
      if (!_sameUser) { _loseAccess(); return; }
      _accept(LiveCursor.fromMap(row));
      if (!terminal) {
        canControl = allowed == true;
        connected = true;
        issue = null;
        lastConfirmedAt = DateTime.now();
      }
      _emit();
    } catch (_) {
      if (!_disposed && !terminal) {
        connected = false;
        issue = 'Could not reach the live session. Local navigation still works.';
        _emit();
      }
    } finally {
      _refreshing = false;
      if (_again && !_disposed && !terminal) {
        _again = false;
        refresh();
      }
    }
  }

  Future<void> publish(int song, int cue) async {
    if (_disposed || terminal || !connected || !isController || writing) return;
    if (!_sameUser) { _loseAccess(); return; }
    writing = true;
    _emit();
    try {
      final result = await _db.rpc('cuemap_set_live_cursor', params: {
        'p_service': spec.serviceId,
        'p_session': cursor.sessionId,
        'p_revision': cursor.revision,
        'p_song': song,
        'p_cue': cue,
      }).timeout(_timeout);
      if (_disposed || terminal) return;
      _accept(LiveCursor.fromMap(result as Map));
      if (!terminal) lastConfirmedAt = DateTime.now();
    } catch (_) {
      if (!_disposed && !terminal) {
        connected = false;
        issue = 'Cue not confirmed. Reconnect before broadcasting again.';
      }
    } finally {
      writing = false;
      _emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopReads();
    super.dispose();
  }
}
