import 'dart:async';

import 'section_types.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'live_session.dart';
import 'live_stage.dart';
import 'live_sync.dart';
import 'live_sync_data.dart';

typedef LiveNotesLoader = Future<Map<String, String>> Function(String roadmapId);

/// A performance surface with optional shared position synchronization.
/// The caller supplies an immutable song snapshot and a user-scoped note loader.
class LiveWorshipPage extends StatefulWidget {
  const LiveWorshipPage({
    super.key,
    required this.serviceName,
    required this.songs,
    required this.abbreviations,
    required this.loadNotes,
    this.sessionValid,
    this.draft = false,
    this.sharedSession,
  });

  final String serviceName;
  final List<LiveSong> songs;
  final Map<String, String> abbreviations;
  final LiveNotesLoader loadNotes;
  final Stream<bool>? sessionValid;
  final bool draft;
  final LiveSyncSpec? sharedSession;

  @override
  State<LiveWorshipPage> createState() => _LiveWorshipPageState();
}

class _LiveWorshipPageState extends State<LiveWorshipPage> with WidgetsBindingObserver {
  static const _background = Color(0xff10151e);
  static const _surface = Color(0xff1b2431);
  static const _border = Color(0xff354254);
  static const _active = Color(0xff9ce4ca);
  static const _muted = Color(0xffb3becf);
  static const _purple = Color(0xffd8b9ff);
  static const _selected = Color(0xff203a39);
  static final _stageTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _active,
      brightness: Brightness.dark,
    ).copyWith(
      primary: _active,
      onPrimary: Color(0xff142b27),
      surface: _surface,
      outline: _border,
    ),
    scaffoldBackgroundColor: _background,
  );

  late final LiveSession _session;
  LiveSyncController? _sync;
  String _syncMode = 'independent';
  String? _syncNotice;
  late List<GlobalKey> _cueKeys;
  late final List<GlobalKey> _queueKeys;
  BuildContext? _queueSheetContext;
  final ScrollController _cueScroll = ScrollController();
  final ScrollController _queueScroll = ScrollController();
  final ScrollController _stageScroll = ScrollController();
  final ScrollController _stageCueScroll = ScrollController();
  bool _focusMode = false;
  bool _rehearsal = false;
  bool _repeatSong = false;
  bool _notesVisible = true;
  bool _sessionActive = true;
  bool _loadingNotes = false;
  bool _notesFailed = false;
  int _noteRequest = 0;
  int _textSize = 24;

  StreamSubscription<bool>? _authSubscription;
  final Map<String, Map<String, String>> _noteCache = {};
  Map<String, String> _notes = const {};

  final Stopwatch _rehearsalClock = Stopwatch();
  Timer? _clockTicker;

  bool get _repeat => _rehearsal && _repeatSong;
  bool get _navigationLocked => !_sessionActive ||
      (_syncMode == 'leading' && _sync?.writing == true && _sync?.connected == true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = LiveSession(widget.songs);
    final spec = widget.sharedSession;
    if (spec != null) {
      _session.goToPosition(spec.initialCursor.songIndex, spec.initialCursor.cueIndex);
      _syncMode = spec.initialLeading ? 'leading' : 'following';
      _sync = LiveSyncController(spec);
    }
    _queueKeys = List.generate(_session.songs.length, (_) => GlobalKey());
    _resetCueKeys();
    _loadForCurrent();
    _authSubscription = widget.sessionValid?.listen(
      (valid) { if (!valid) _invalidateSession(); },
      onError: (Object _) => _invalidateSession(),
    );
    _sync?.addListener(_onSyncChanged);
    _sync?.start();
    if (_sync != null) {
      _scrollToCue();
      _scrollToQueue();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _sessionActive) {
      // The normal RLS-checked refresh handles permission and cursor changes.
      // It never broadcasts local changes or automatically resumes a paused leader.
      final sync = _sync;
      if (sync != null) unawaited(sync.refresh());
    }
  }

  void _invalidateSession() {
    if (!mounted || !_sessionActive) return;
    _clockTicker?.cancel();
    _rehearsalClock.stop();
    setState(() {
      _sessionActive = false;
      _notesVisible = false;
      _noteRequest++;
      _noteCache.clear();
      _notes = const {};
      _loadingNotes = false;
      _notesFailed = false;
      _focusMode = false;
    });
    final sheet = _queueSheetContext;
    if (sheet != null && sheet.mounted && ModalRoute.of(sheet)?.isCurrent == true) {
      Navigator.of(sheet).pop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _noteRequest++;
    _authSubscription?.cancel();
    _sync?.removeListener(_onSyncChanged);
    _sync?.dispose();
    _noteCache.clear();
    _clockTicker?.cancel();
    _rehearsalClock.stop();
    _cueScroll.dispose();
    _queueScroll.dispose();
    _stageScroll.dispose();
    _stageCueScroll.dispose();
    super.dispose();
  }

  void _resetCueKeys() {
    _cueKeys = List.generate(_session.current?.sections.length ?? 0, (_) => GlobalKey());
  }

  /// Called during initialization or within a setState navigation mutation.
  /// Clear stale display state immediately. Late responses for an old request
  /// are ignored; no note from another song can flash on the current song.
  void _loadForCurrent({bool refresh = false}) {
    final request = ++_noteRequest;
    _notes = const {};
    _loadingNotes = false;
    _notesFailed = false;
    final song = _session.current;
    if (!_notesVisible || !_sessionActive || song == null || !song.available) return;
    final id = song.roadmapId;
    if (!refresh && _noteCache.containsKey(id)) {
      _notes = _noteCache[id]!;
      return;
    }
    if (refresh) _noteCache.remove(id);
    _loadingNotes = true;
    unawaited(_fetchNotes(id, request));
  }

  Future<void> _fetchNotes(String id, int request) async {
    try {
      final notes = await widget.loadNotes(id);
      if (!mounted || !_sessionActive || request != _noteRequest ||
          !_notesVisible || _session.current?.roadmapId != id) return;
      setState(() {
        _notes = Map<String, String>.unmodifiable(notes);
        _noteCache[id] = _notes;
        _loadingNotes = false;
      });
    } catch (_) {
      if (!mounted || !_sessionActive || request != _noteRequest) return;
      setState(() {
        _notes = const {};
        _loadingNotes = false;
        _notesFailed = true;
      });
    }
  }

  void _toggleNotes() {
    if (!_sessionActive) return;
    setState(() {
      _notesVisible = !_notesVisible;
      _loadForCurrent();
    });
  }

  void _refreshNotes() {
    if (!_sessionActive || !_notesVisible) return;
    setState(() => _loadForCurrent(refresh: true));
  }

  // A user action while following means independent navigation. Only the
  // authorized connected leader can broadcast; rehearsal never broadcasts.
  void _navigate(bool Function() action, {bool scroll = true}) {
    if (_navigationLocked) return;
    final sync = _sync;
    if (sync == null) {
      _applyNavigation(action, scroll: scroll);
      return;
    }
    if (_syncMode == 'following' ||
        (_syncMode == 'leading' && (!sync.connected || !sync.isController))) {
      setState(() { _syncMode = 'independent'; _syncNotice = null; });
    }
    final changed = _applyNavigation(action, scroll: scroll);
    if (changed && _syncMode == 'leading' && !_rehearsal) {
      sync.publish(_session.songIndex, _session.sectionIndex);
    }
  }

  void _onSyncChanged() {
    final sync = _sync;
    if (!mounted || !_sessionActive || sync == null) return;
    if (sync.unavailable) {
      _invalidateSession();
      return;
    }
    if (!sync.connected || sync.terminal ||
        (_syncMode == 'leading' && !sync.isController)) {
      setState(() {
        if (_syncMode == 'leading' && sync.connected && !sync.isController) {
          _syncNotice = 'Live control changed. Follow the new leader or continue independently.';
        } else if (_syncMode != 'independent' && !sync.connected && !sync.terminal) {
          _syncNotice = 'Rejoin when ready; your local changes are not broadcast.';
        }
        _syncMode = 'independent';
      });
      return;
    }
    if ((_syncMode == 'following' || (_syncMode == 'leading' && !sync.writing)) &&
        sync.cursor.isValidFor(_session)) {
      _applyNavigation(() => _session.goToPosition(sync.cursor.songIndex, sync.cursor.cueIndex));
    }
    setState(() {});
  }

  void _resumeSync() {
    final sync = _sync;
    if (!_sessionActive || sync == null || !sync.connected || sync.terminal ||
        sync.writing || !sync.cursor.isValidFor(_session)) return;
    setState(() {
      _syncMode = sync.isController ? 'leading' : 'following';
      _syncNotice = null;
      _rehearsal = false;
      _repeatSong = false;
      _rehearsalClock.stop();
      _clockTicker?.cancel();
    });
    _applyNavigation(() => _session.goToPosition(sync.cursor.songIndex, sync.cursor.cueIndex));
  }

  Widget _syncBar(bool compact) {
    final sync = _sync!;
    final isLeading = _syncMode == 'leading';
    final isIndependent = _syncMode == 'independent';
    final label = sync.ended ? 'Session ended'
        : sync.replaced ? 'New session available'
        : !sync.connected ? 'Connection lost · Independent'
        : isLeading ? (sync.writing ? 'Leading · Awaiting confirmation…' : 'Leading live')
        : isIndependent ? (sync.isController ? 'Controller · Broadcast paused' : 'Independent mode') : 'Following live';
    final color = sync.connected && !sync.terminal ? _active : const Color(0xffffcf89);
    final checkedAt = sync.lastConfirmedAt;
    final checkedLabel = checkedAt == null ? 'Awaiting first server check'
        : 'Last confirmed ${TimeOfDay.fromDateTime(checkedAt).format(context)}';
    return Container(
      width: double.infinity,
      color: _surface,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: Wrap(
        spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Tooltip(message: checkedLabel, child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(sync.connected ? Icons.sensors : Icons.wifi_off, size: 18, color: color),
            const SizedBox(width: 7),
            Flexible(child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
          ])),
          if (sync.connected && !sync.terminal)
            if (isIndependent)
              TextButton.icon(
                onPressed: sync.writing ? null : _resumeSync,
                icon: Icon(sync.isController ? Icons.settings_remote : Icons.sync, size: 17),
                label: Text(sync.isController ? 'Resume broadcast' : 'Follow leader'),
              )
            else
              TextButton.icon(
                onPressed: sync.writing ? null : () => setState(() { _syncMode = 'independent'; _syncNotice = null; }),
                icon: const Icon(Icons.pan_tool_alt_outlined, size: 17),
                label: const Text('Go independent'),
              ),
          if (!sync.connected && !sync.terminal)
            TextButton(onPressed: () => sync.refresh(), child: const Text('Retry connection')),
          if (!compact && sync.connected && !sync.terminal)
            Text(checkedLabel, style: const TextStyle(color: _muted, fontSize: 12)),
          if (sync.terminal || !sync.connected)
            Tooltip(message: sync.issue ?? '', child: Text(sync.issue ?? '', maxLines: compact ? 1 : 3,
              overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: 12)))
          else if (isIndependent && _syncNotice != null)
            Tooltip(message: _syncNotice!, child: Text(_syncNotice!, maxLines: compact ? 1 : 3,
              overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: 12))),
        ],
      ),
    );
  }

  bool _applyNavigation(bool Function() action, {bool scroll = true}) {
    if (!_sessionActive) return false;
    final previous = _session.songIndex;
    final changed = action();
    if (!changed) return false;
    final changedSong = previous != _session.songIndex;
    setState(() {
      if (changedSong) {
        _resetCueKeys();
        _loadForCurrent();
      }
    });
    if (changedSong) _scrollToQueue();
    if (scroll) _scrollToCue();
    return true;
  }

  void _scrollToCue() {
    final song = _session.songIndex;
    final index = _session.sectionIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sessionActive || song != _session.songIndex ||
          index != _session.sectionIndex) return;
      if (_focusMode) {
        if (_stageScroll.hasClients) _stageScroll.jumpTo(0);
        if (_stageCueScroll.hasClients) {
          final max = _stageCueScroll.position.maxScrollExtent;
          final target = (index * LiveStagePanel.cueTileExtent - LiveStagePanel.cueTileExtent).clamp(0.0, max).toDouble();
          _stageCueScroll.jumpTo(target);
        }
        return;
      }
      if (index < 0) {
        if (_cueScroll.hasClients) _cueScroll.jumpTo(0);
        return;
      }
      if (index >= _cueKeys.length) return;
      final target = _cueKeys[index].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.08,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _scrollToQueue() {
    final index = _session.songIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sessionActive || index != _session.songIndex || index >= _queueKeys.length) return;
      final target = _queueKeys[index].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, alignment: 0.32, duration: const Duration(milliseconds: 140));
      }
    });
  }

  void _previousSong() => _navigate(_session.previousSong);
  void _nextSong() => _navigate(_session.nextSong);
  void _previousCue() => _navigate(() => _session.retreat(repeat: _repeat));
  void _nextCue() => _navigate(() => _session.advance(repeat: _repeat));

  void _selectSong(int index) {
    if (index == _session.songIndex) {
      _scrollToCue();
      return;
    }
    _navigate(() => _session.goToSong(index));
  }

  void _restartSong() {
    _navigate(_session.restartSong);
    _scrollToCue();
  }

  void _adjustText(int difference) {
    if (!_sessionActive) return;
    final next = (_textSize + difference).clamp(18, 40).toInt();
    if (next == _textSize) return;
    setState(() => _textSize = next);
    _scrollToCue();
  }

  void _toggleFocus() {
    if (!_sessionActive) return;
    setState(() => _focusMode = !_focusMode);
    _scrollToCue();
    if (!_focusMode) _scrollToQueue();
  }

  void _toggleRehearsal() {
    if (!_sessionActive || (_sync?.writing == true && _syncMode == 'leading')) return;
    setState(() {
      _rehearsal = !_rehearsal;
      if (_rehearsal) {
        _focusMode = false;
        _syncMode = 'independent';
        _syncNotice = null;
      }
      if (!_rehearsal) {
        _rehearsalClock.stop();
        _clockTicker?.cancel();
      }
    });
    if (_rehearsal && !_focusMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _cueScroll.hasClients) {
          _cueScroll.animateTo(0, duration: const Duration(milliseconds: 150), curve: Curves.easeOut);
        }
      });
    } else {
      _scrollToCue();
    }
  }

  void _toggleClock() {
    if (!_sessionActive || !_rehearsal) return;
    setState(() {
      if (_rehearsalClock.isRunning) {
        _rehearsalClock.stop();
        _clockTicker?.cancel();
      } else {
        _rehearsalClock.start();
        _clockTicker?.cancel();
        _clockTicker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      }
    });
  }

  void _resetClock() {
    if (!_sessionActive) return;
    setState(() => _rehearsalClock.reset());
  }

  String get _clockText {
    final elapsed = _rehearsalClock.elapsed;
    final hours = elapsed.inHours;
    final mins = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours == 0 ? '$mins:$secs' : '$hours:$mins:$secs';
  }

  void _back() {
    if (_focusMode) {
      setState(() => _focusMode = false);
      _scrollToCue();
      _scrollToQueue();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  String _abbr(LiveCue cue) => sectionAbbreviation(cue.type, widget.abbreviations);

  Widget _icon({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool active = false,
  }) => IconButton(
    tooltip: tooltip,
    icon: Icon(icon, color: onPressed == null ? null : active ? _active : const Color(0xffe8eef8)),
    onPressed: onPressed,
    style: IconButton.styleFrom(
      minimumSize: const Size(46, 46),
      backgroundColor: active ? _selected : null,
    ),
  );

  Future<void> _openQueue() async {
    if (!_sessionActive || _session.songs.isEmpty || _queueSheetContext != null) return;
    try {
      final picked = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _surface,
        builder: (ctx) {
          _queueSheetContext = ctx;
          return Theme(
            data: _stageTheme,
            child: SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.70,
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 10, 4),
                    child: Row(children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Song order', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          Text(widget.serviceName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted)),
                        ],
                      )),
                      IconButton(tooltip: 'Close song order', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                    ]),
                  ),
                  Expanded(child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                    children: [
                      for (var i = 0; i < _session.songs.length; i++)
                        _queueItem(i, () => Navigator.pop(ctx, i)),
                    ],
                  )),
                ]),
              ),
            ),
          );
        },
      );
      if (picked != null && mounted && _sessionActive && !_navigationLocked) _selectSong(picked);
    } finally {
      _queueSheetContext = null;
    }
  }

  Widget _queueItem(int index, VoidCallback onTap) {
    final s = _session.songs[index];
    final current = _session.songIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: current ? _selected : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: current ? _active : Colors.transparent),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _navigationLocked ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(children: [
              SizedBox(
                width: 32,
                child: current
                    ? const Icon(Icons.play_arrow_rounded, color: _active, size: 23)
                    : Text('${index + 1}', textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(
                    fontSize: 15,
                    fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                    color: current ? _active : const Color(0xfff1f4f8),
                  )),
                  if (s.metadata.isNotEmpty)
                    Text(s.metadata, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: 12)),
                  if (!s.available)
                    const Text('Roadmap unavailable', style: TextStyle(color: Color(0xffffb4a9), fontSize: 12)),
                ],
              )),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _sideQueue() => Container(
    width: 252,
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
    decoration: BoxDecoration(
      color: _surface,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.serviceName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Text('${_session.songs.length} songs', style: const TextStyle(color: _muted)),
        const SizedBox(height: 12),
        const Divider(height: 1, color: _border),
        const SizedBox(height: 8),
        Expanded(child: SingleChildScrollView(
          controller: _queueScroll,
          child: Column(children: [
            for (var i = 0; i < _session.songs.length; i++)
              KeyedSubtree(key: _queueKeys[i], child: _queueItem(i, () => _selectSong(i))),
          ]),
        )),
      ],
    ),
  );

  Widget _toolbar(bool wide, bool sidebar, bool compact) {
    final current = _session.current;
    final subtitle = [
      if (widget.draft) 'Draft preview',
      if (_rehearsal) 'Rehearsal' else 'Live worship',
      if (_focusMode) 'Stage view',
      if (current?.metadata.isNotEmpty == true) current!.metadata,
    ].join(' • ');

    final actions = Wrap(
      spacing: 2,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.end,
      children: [
        if (!sidebar) _icon(tooltip: 'Open song order', icon: Icons.queue_music, onPressed: _openQueue),
        _icon(tooltip: _focusMode ? 'Exit focus mode' : 'Enter focus mode',
          icon: _focusMode ? Icons.fullscreen_exit : Icons.fullscreen, onPressed: _toggleFocus, active: _focusMode),
        _icon(tooltip: _notesVisible ? 'Hide my personal notes' : 'Show my personal notes',
          icon: _notesVisible ? Icons.visibility : Icons.visibility_off, onPressed: _toggleNotes, active: _notesVisible),
        if (compact) PopupMenuButton<String>(
          tooltip: 'Performance options',
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            switch (value) {
              case 'smaller': _adjustText(-2); break;
              case 'larger': _adjustText(2); break;
              case 'rehearsal': _toggleRehearsal(); break;
              case 'restart': _restartSong(); break;
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'smaller', enabled: _textSize > 18, child: const Text('Decrease cue text size')),
            PopupMenuItem(value: 'larger', enabled: _textSize < 40, child: const Text('Increase cue text size')),
            PopupMenuItem(value: 'rehearsal', enabled: !_navigationLocked, child: Text(_rehearsal ? 'Leave rehearsal mode' : 'Enter rehearsal mode')),
            PopupMenuItem(value: 'restart', enabled: current != null && !_navigationLocked, child: const Text('Restart current song')),
          ],
        ) else ...[
          _icon(tooltip: 'Decrease cue text size', icon: Icons.text_decrease, onPressed: _textSize > 18 ? () => _adjustText(-2) : null),
          Text('$_textSize', style: const TextStyle(fontSize: 13, color: _muted)),
          _icon(tooltip: 'Increase cue text size', icon: Icons.text_increase, onPressed: _textSize < 40 ? () => _adjustText(2) : null),
          _icon(tooltip: _rehearsal ? 'Leave rehearsal mode' : 'Enter rehearsal mode',
            icon: Icons.timer_outlined, onPressed: _navigationLocked ? null : _toggleRehearsal, active: _rehearsal),
          _icon(tooltip: 'Restart current song', icon: Icons.replay, onPressed: current == null || _navigationLocked ? null : _restartSong),
        ],
      ],
    );

    final title = Row(children: [
      _icon(
        tooltip: _focusMode ? 'Leave focus' : 'Return to service planner',
        icon: _focusMode ? Icons.fullscreen_exit : Icons.arrow_back,
        onPressed: _back,
      ),
      const SizedBox(width: 4),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(current?.title ?? 'Live worship', maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: wide ? 27 : 22, fontWeight: FontWeight.w700, letterSpacing: -0.35)),
          Text(subtitle, style: const TextStyle(color: _muted, fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      )),
    ]);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: wide
          ? Row(children: [Expanded(child: title), const SizedBox(width: 8), actions])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              title,
              const SizedBox(height: 3),
              Align(alignment: Alignment.center, child: actions),
            ]),
    );
  }

  Widget _rehearsalPanel() => Container(
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(color: _surface, border: Border.all(color: _border), borderRadius: BorderRadius.circular(14)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Rehearsal tools', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(_clockText, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700)),
            OutlinedButton.icon(
              onPressed: _toggleClock,
              icon: Icon(_rehearsalClock.isRunning ? Icons.pause : Icons.play_arrow),
              label: Text(_rehearsalClock.isRunning ? 'Pause' : 'Start timer'),
            ),
            IconButton(tooltip: 'Reset rehearsal timer', onPressed: _resetClock, icon: const Icon(Icons.restart_alt)),
            FilterChip(
              label: const Text('Repeat song'),
              selected: _repeatSong,
              onSelected: (value) => setState(() => _repeatSong = value),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _noteStatus() {
    if (!_notesVisible) return const SizedBox.shrink();
    if (_loadingNotes) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 8),
          Expanded(child: Text('Loading my notes…', style: TextStyle(color: _purple))),
        ]),
      );
    }
    if (_notesFailed) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          const Expanded(child: Text('Personal notes unavailable. Shared cues are still ready.', style: TextStyle(color: _muted))),
          TextButton(onPressed: _refreshNotes, child: const Text('Retry')),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        const Icon(Icons.sticky_note_2_outlined, color: _purple, size: 16),
        const SizedBox(width: 6),
        Expanded(child: Text(
          _notes.isEmpty ? 'No personal notes for this song' : 'My notes • hide before screen sharing',
          style: const TextStyle(color: _purple, fontSize: 12),
        )),
        IconButton(
          tooltip: 'Refresh my notes',
          icon: const Icon(Icons.refresh, size: 18),
          onPressed: _refreshNotes,
          visualDensity: VisualDensity.compact,
        ),
      ]),
    );
  }

  Widget _cueCard(LiveCue cue, int index) {
    final active = index == _session.sectionIndex;
    final note = _notesVisible && cue.sectionId != null ? _notes[cue.sectionId] : null;
    final label = _abbr(cue);
    return Padding(
      key: _cueKeys[index],
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: active,
        button: true,
        child: Material(
          color: active ? _selected : _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: active ? _active : _border, width: active ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _navigationLocked ? null : () => _navigate(() => _session.selectCue(index), scroll: false),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 15, horizontal: _focusMode ? 18 : 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: label.length > 4 ? 66 : 52,
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: active ? _active : _border),
                      color: active ? _active : _background,
                    ),
                    child: Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: label.length > 4 ? 13 : 18, fontWeight: FontWeight.w800,
                        color: active ? const Color(0xff142b27) : const Color(0xfff0f5fa))),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(cue.type, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: active ? _active : _muted)),
                          if (active) const Text('CURRENT CUE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8, color: _active)),
                          if (cue.bars.trim().isNotEmpty)
                            Text('${cue.bars} bars', style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        cue.instructions.trim().isEmpty ? '—' : cue.instructions,
                        style: TextStyle(
                          color: const Color(0xfff5f7fb),
                          fontSize: _textSize.toDouble(),
                          height: 1.3,
                          fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                      if (note != null && note.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          decoration: const BoxDecoration(border: Border(left: BorderSide(color: _purple, width: 3))),
                          padding: const EdgeInsets.only(left: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('MY NOTE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _purple, letterSpacing: .6)),
                              const SizedBox(height: 3),
                              Text(note, style: TextStyle(color: _purple, fontSize: (_textSize - 3).toDouble(), height: 1.3)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roadmap() {
    final song = _session.current;
    if (song == null) {
      return const Center(child: Text('No songs in this service.'));
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _focusMode ? 1200 : 950),
        child: Scrollbar(
          controller: _cueScroll,
          child: SingleChildScrollView(
            controller: _cueScroll,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_rehearsal && !_focusMode) _rehearsalPanel(),
                if (!_focusMode || _notesFailed || _loadingNotes) _noteStatus(),
                if (song.sections.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(30),
                    decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(12)),
                    child: Text(
                      song.available ? 'No roadmap cues have been added to this song.' : 'This roadmap is no longer available in the team library.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: _textSize.toDouble(), color: _muted),
                    ),
                  ),
                for (var i = 0; i < song.sections.length; i++)
                  _cueCard(song.sections[i], i),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottom(bool wide, bool compact) {
    final current = _session.current;
    final upcoming = _session.upcoming;
    final total = current?.sections.length ?? 0;
    final cueNumber = _session.sectionIndex + 1;
    final lastCue = total == 0 || cueNumber >= total;
    final stepName = lastCue && !_repeat && _session.hasNextSong ? 'Next song' : 'Next cue';
    final progressLabel = current == null
        ? 'No songs'
        : 'Song ${_session.songIndex + 1}/${_session.songs.length}  •  Cue $cueNumber/$total';
    final queueControls = Row(children: [
      _icon(tooltip: 'Previous song', icon: Icons.skip_previous_rounded, onPressed: !_navigationLocked && _session.hasPreviousSong ? _previousSong : null),
      Expanded(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(upcoming == null ? 'End of service' : 'UP NEXT', style: const TextStyle(color: _muted, fontSize: 11, fontWeight: FontWeight.w600)),
            if (upcoming != null)
              Text(upcoming.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      )),
      _icon(tooltip: 'Go to next song', icon: Icons.skip_next_rounded, onPressed: !_navigationLocked && _session.hasNextSong ? _nextSong : null),
    ]);
    final cueControls = Row(children: [
      Expanded(child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: Size(0, compact ? 48 : 54), padding: const EdgeInsets.symmetric(horizontal: 7)),
        onPressed: !_navigationLocked && _session.canRetreat(repeat: _repeat) ? _previousCue : null,
        icon: const Icon(Icons.arrow_upward),
        label: const Text('Previous cue'),
      )),
      const SizedBox(width: 8),
      Expanded(child: FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: Size(0, compact ? 48 : 54), padding: const EdgeInsets.symmetric(horizontal: 7)),
        onPressed: !_navigationLocked && _session.canAdvance(repeat: _repeat) ? _nextCue : null,
        icon: const Icon(Icons.arrow_downward),
        label: Text(stepName),
      )),
    ]);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: const BoxDecoration(color: _surface, border: Border(top: BorderSide(color: _border))),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(child: Text(progressLabel, style: const TextStyle(color: _muted, fontSize: 12))),
                if (current != null)
                  Expanded(child: Text('Next: ${_session.nextCueLabel(repeat: _repeat)}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end, style: const TextStyle(color: _active, fontSize: 12, fontWeight: FontWeight.w600))),
              ]),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: _session.positionFraction,
                semanticsLabel: 'Position in saved service sequence: ${_session.positionNumber} of ${_session.positionCount}',
                // Accessibility range values must be numeric on Flutter 3.50.
                semanticsValue: (_session.positionFraction * 100).round().toString(),
                minHeight: 3,
                borderRadius: BorderRadius.circular(4),
                backgroundColor: _border,
                color: _active,
              ),
              const SizedBox(height: 8),
              if (wide)
                Row(children: [
                  Expanded(flex: 2, child: queueControls),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: cueControls),
                ])
              else ...[
                queueControls,
                const SizedBox(height: 6),
                cueControls,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _workspace(bool sidebar) {
    if (_focusMode) {
      return LiveStagePanel(
        session: _session,
        abbreviations: widget.abbreviations,
        textSize: _textSize,
        repeat: _repeat,
        notesVisible: _notesVisible,
        notes: _notes,
        noteStatus: _noteStatus(),
        onSelectCue: _navigationLocked ? null : (i) => _navigate(() => _session.selectCue(i)),
        scrollController: _stageScroll,
        cueStripController: _stageCueScroll,
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(sidebar ? 14 : 0, sidebar ? 12 : 0, sidebar ? 12 : 0, sidebar ? 12 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sidebar) ...[
            _sideQueue(),
            const SizedBox(width: 8),
          ],
          Expanded(child: _roadmap()),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_focusMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _focusMode) {
          setState(() => _focusMode = false);
          _scrollToCue();
          _scrollToQueue();
        }
      },
      child: Theme(
        data: _stageTheme,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): _previousSong,
            const SingleActivator(LogicalKeyboardKey.arrowRight): _nextSong,
            const SingleActivator(LogicalKeyboardKey.arrowUp): _previousCue,
            const SingleActivator(LogicalKeyboardKey.arrowDown): _nextCue,
            const SingleActivator(LogicalKeyboardKey.space): _nextCue,
            const SingleActivator(LogicalKeyboardKey.home): _restartSong,
            const SingleActivator(LogicalKeyboardKey.keyF): _toggleFocus,
            const SingleActivator(LogicalKeyboardKey.keyN): _toggleNotes,
            const SingleActivator(LogicalKeyboardKey.equal): () => _adjustText(2),
            const SingleActivator(LogicalKeyboardKey.minus): () => _adjustText(-2),
            const SingleActivator(LogicalKeyboardKey.escape): _back,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: _background,
              body: SafeArea(
                child: !_sessionActive
                    ? Center(child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text('Session ended', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          const Text('Return to the service planner and sign in again before reopening live mode.', textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(onPressed: _back, child: const Text('Return to planner')),
                        ]),
                      ))
                    : LayoutBuilder(builder: (ctx, box) {
                        final compact = box.maxHeight < 580;
                        final wide = box.maxWidth >= 820 || (compact && box.maxWidth >= 650);
                        final side = box.maxWidth >= 1050 && !_focusMode;
                        return Column(children: [
                          _toolbar(wide, side, compact),
                          if (_sync != null) _syncBar(compact),
                          Expanded(child: _workspace(side)),
                          _bottom(wide, compact),
                        ]);
                      }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
