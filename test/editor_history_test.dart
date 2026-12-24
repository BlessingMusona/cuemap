import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/editor_history.dart';

void main() {
  final t = DateTime(2026, 1, 1);
  test('typing groups within the window; separate fields do not', () {
    final h = EditorHistory();
    h.record('a', 'ab', field: 'cue-1', at: t);
    h.record('ab', 'abc', field: 'cue-1', at: t.add(const Duration(milliseconds: 100)));
    h.record('abc', 'abcd', field: 'cue-2', at: t.add(const Duration(milliseconds: 200)));
    expect(h.undo('abcd'), 'abc');
    expect(h.undo('abc'), 'a');
    expect(h.canUndo, isFalse);
    expect(h.redo('a'), 'abc');
    expect(h.redo('abc'), 'abcd');
  });
  test('new edit invalidates redo; no-op does not', () {
    final h = EditorHistory();
    h.record('a', 'b');
    expect(h.undo('b'), 'a');
    h.record('a', 'a');
    expect(h.canRedo, isTrue);
    h.record('a', 'c');
    expect(h.canRedo, isFalse);
    expect(h.undo('c'), 'a');
  });
  test('time gap or break creates a separate history step', () {
    final h = EditorHistory();
    h.record('a', 'b', field: 'cue', at: t);
    h.record('b', 'c', field: 'cue', at: t.add(const Duration(seconds: 2)));
    h.breakGroup();
    h.record('c', 'd', field: 'cue', at: t.add(const Duration(milliseconds: 2100)));
    expect(h.undo('d'), 'c');
    expect(h.undo('c'), 'b');
    expect(h.undo('b'), 'a');
  });
  test('history limit and reset', () {
    final h = EditorHistory(limit: 2);
    h.record('a', 'b');
    h.record('b', 'c');
    h.record('c', 'd');
    expect(h.undo('d'), 'c');
    expect(h.undo('c'), 'b');
    expect(h.undo('b'), isNull);
    h.clear();
    expect(h.canRedo, isFalse);
    expect(h.canUndo, isFalse);
  });
}
