import 'dart:async';

/// Limits each batch to the negotiated window and leaves room for link traffic.
int transferWindowSize(int negotiated) => negotiated.clamp(1, 4);

/// Submits an ordered batch of offsets, then delivers the replies in file order.
/// Drain outstanding replies before the caller closes or aborts its transfer.
Future<void> transferInWindows<T>({
  required int total,
  required int chunk,
  required int window,
  required Future<T> Function(int offset, int length) request,
  required FutureOr<void> Function(T reply, int confirmed) accept,
}) async {
  if (chunk <= 0) throw ArgumentError.value(chunk, 'chunk');
  final batchSize = transferWindowSize(window);
  for (var offset = 0; offset < total;) {
    final batch = <({int end, Future<({T? value, AsyncError? error})> reply})>[];
    while (offset < total && batch.length < batchSize) {
      final remaining = total - offset;
      final length = remaining < chunk ? remaining : chunk;
      final start = offset;
      final pending = Future<T>.sync(() => request(start, length));
      offset += length;
      batch.add((
        end: offset,
        reply: pending.then<({T? value, AsyncError? error})>(
          (value) => (value: value, error: null),
          onError: (Object error, StackTrace stack) =>
              (value: null, error: AsyncError(error, stack)),
        ),
      ));
    }
    try {
      for (final block in batch) {
        final result = await block.reply;
        if (result.error case final error?) {
          Error.throwWithStackTrace(error.error, error.stackTrace);
        }
        await accept(result.value as T, block.end);
      }
    } catch (_) {
      await Future.wait(batch.map((block) => block.reply));
      rethrow;
    }
  }
}
