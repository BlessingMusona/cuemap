/// In-memory history for a single arrangement. Snapshots are immutable strings
/// so subsequent edits cannot mutate history. Consecutive typing in one field
/// is grouped, while structural edits always create their own undo step.
class EditorHistory {
  EditorHistory({this.limit = 80, this.typingWindow = const Duration(milliseconds: 850)})
      : assert(limit > 0);

  final int limit;
  final Duration typingWindow;
  final List<String> _undo = [];
  final List<String> _redo = [];
  String? _field;
  DateTime? _lastEdit;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void breakGroup() {
    _field = null;
    _lastEdit = null;
  }

  void clear() {
    _undo.clear();
    _redo.clear();
    breakGroup();
  }

  void record(String before, String after, {String? field, DateTime? at}) {
    if (before == after) return;
    final now = at ?? DateTime.now();
    final elapsed = _lastEdit == null ? null : now.difference(_lastEdit!);
    final group = field != null &&
        field == _field &&
        elapsed != null &&
        !elapsed.isNegative &&
        elapsed <= typingWindow &&
        _undo.isNotEmpty;
    if (!group) {
      _undo.add(before);
      if (_undo.length > limit) _undo.removeAt(0);
    }
    _redo.clear();
    _field = field;
    _lastEdit = field == null ? null : now;
  }

  String? undo(String current) {
    breakGroup();
    if (!canUndo) return null;
    _redo.add(current);
    return _undo.removeLast();
  }

  String? redo(String current) {
    breakGroup();
    if (!canRedo) return null;
    _undo.add(current);
    if (_undo.length > limit) _undo.removeAt(0);
    return _redo.removeLast();
  }
}
