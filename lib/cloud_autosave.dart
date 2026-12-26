import 'dart:async';

/// Debounce edits and serialize cloud writes. The writer captures its own
/// immutable snapshot and advances its baseline/revision only on success.
/// Changes made during a write are saved in a subsequent write, never in
/// parallel. Failed saves remain dirty until the user edits or retries.
class CloudAutosave {
  CloudAutosave({
    required this.needsSave,
    required this.write,
    this.delay = const Duration(milliseconds: 900),
  });

  final bool Function() needsSave;
  final Future<bool> Function() write;
  final Duration delay;
  Timer? _timer;
  Future<bool>? _inFlight;
  bool _disposed = false;

  void schedule() {
    cancelPending();
    if (_disposed || _inFlight != null || !needsSave()) return;
    _timer = Timer(delay, () => unawaited(flush()));
  }

  void cancelPending() {
    _timer?.cancel();
    _timer = null;
  }

  /// Flushes any pending changes and waits for the entire serialized queue.
  /// Also serves as the explicit retry path after a failure.
  Future<bool> flush() {
    cancelPending();
    if (_disposed) return Future.value(false);
    if (_inFlight != null) return _inFlight!;
    final completion = Completer<bool>();
    _inFlight = completion.future;
    unawaited(_drain(completion));
    return completion.future;
  }

  Future<void> _drain(Completer<bool> completion) async {
    var success = true;
    try {
      while (!_disposed && needsSave()) {
        if (!await write()) {
          success = false;
          break;
        }
      }
    } catch (_) {
      success = false;
    } finally {
      _inFlight = null;
      completion.complete(success && !_disposed);
    }
  }

  void dispose() {
    _disposed = true;
    cancelPending();
  }
}
