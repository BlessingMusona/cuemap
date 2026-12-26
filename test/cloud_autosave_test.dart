import 'dart:async';

import 'package:cuemap/cloud_autosave.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('debounces a burst and persists only the latest snapshot', (tester) async {
    var draft = 'start';
    var saved = draft;
    final writes = <String>[];
    final queue = CloudAutosave(
      needsSave: () => draft != saved,
      write: () async {
        writes.add(draft);
        saved = draft;
        return true;
      },
    );
    draft = 'a';
    queue.schedule();
    await tester.pump(const Duration(milliseconds: 500));
    draft = 'ab';
    queue.schedule();
    await tester.pump(const Duration(milliseconds: 800));
    expect(writes, isEmpty);
    await tester.pump(const Duration(milliseconds: 100));
    expect(writes, ['ab']);
    queue.dispose();
  });

  testWidgets('flush serializes writes and captures edits during an in-flight save', (tester) async {
    var draft = 'first';
    var saved = '';
    final writes = <String>[];
    final first = Completer<void>();
    final queue = CloudAutosave(
      needsSave: () => draft != saved,
      write: () async {
        final snapshot = draft;
        writes.add(snapshot);
        if (writes.length == 1) await first.future;
        saved = snapshot;
        return true;
      },
    );
    final flush = queue.flush();
    draft = 'second';
    queue.schedule();
    expect(writes, ['first']);
    final sameFlush = queue.flush();
    expect(sameFlush, same(flush));
    first.complete();
    await tester.pump();
    expect(await flush, isTrue);
    expect(writes, ['first', 'second']);
    expect(saved, 'second');
    queue.dispose();
  });

  testWidgets('failed save stops and can be explicitly retried', (tester) async {
    var dirty = true;
    var succeed = false;
    var attempts = 0;
    final queue = CloudAutosave(
      needsSave: () => dirty,
      write: () async {
        attempts++;
        if (succeed) dirty = false;
        return succeed;
      },
    );
    expect(await queue.flush(), isFalse);
    expect(dirty, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, 1);
    succeed = true;
    expect(await queue.flush(), isTrue);
    expect(attempts, 2);
    expect(dirty, isFalse);
    queue.dispose();
  });

  testWidgets('disposing cancels a scheduled write', (tester) async {
    var writes = 0;
    final queue = CloudAutosave(
      needsSave: () => true,
      write: () async { writes++; return false; },
    );
    queue.schedule();
    queue.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(writes, 0);
  });
}
