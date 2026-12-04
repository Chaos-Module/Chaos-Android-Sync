import 'dart:async';
import 'dart:collection';

/// Limits in-flight requests to the negotiated window and leaves room for link traffic.
int transferWindowSize(int negotiated) => negotiated.clamp(1, 4);

/// Keeps a bounded number of requests in flight and delivers replies in file order.
/// Drain outstanding replies before the caller closes or aborts its transfer.
Future<void> transferInWindows<T>({
  required int total,
  required int chunk,
  required int window,
  required Future<T> Function(int offset, int length) request,
  required FutureOr<void> Function(T reply, int confirmed) accept,
}) async {
  if (chunk <= 0) throw ArgumentError.value(chunk, 'chunk');
  final windowSize = transferWindowSize(window);
  final pending =
      Queue<({int end, Future<({T? value, AsyncError? error})> reply})>();
  var offset = 0;

  void fillWindow() {
    while (offset < total && pending.length < windowSize) {
      final remaining = total - offset;
      final length = remaining < chunk ? remaining : chunk;
      final start = offset;
      final result = Future<T>.sync(() => request(start, length));
      offset += length;
      pending.add((
        end: offset,
        reply: result.then<({T? value, AsyncError? error})>(
          (value) => (value: value, error: null),
          onError: (Object error, StackTrace stack) =>
              (value: null, error: AsyncError(error, stack)),
        ),
      ));
    }
  }

  fillWindow();
  try {
    while (pending.isNotEmpty) {
      final block = pending.removeFirst();
      final result = await block.reply;
      if (result.error case final error?) {
        Error.throwWithStackTrace(error.error, error.stackTrace);
      }
      await accept(result.value as T, block.end);
      fillWindow();
    }
  } catch (_) {
    await Future.wait(pending.map((block) => block.reply));
    rethrow;
  }
}
