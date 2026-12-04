import 'dart:async';

import 'package:chaos_bandpack/chaos/transfer_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('窗口每确认一块就补发下一块，乱序回执仍按文件顺序交付', () async {
    final requests = <int, Completer<int>>{};
    final progress = <int>[];
    final transfer = transferInWindows<int>(
      total: 6,
      chunk: 1,
      window: 8,
      request: (offset, _) => (requests[offset] = Completer<int>()).future,
      accept: (reply, end) {
        expect(reply + 1, end);
        progress.add(end);
      },
    );
    expect(requests.keys, [0, 1, 2, 3]);
    for (final index in [3, 2]) {
      requests[index]!.complete(index);
    }
    await Future<void>.delayed(Duration.zero);
    expect(progress, isEmpty);
    requests[0]!.complete(0);
    await Future<void>.delayed(Duration.zero);
    expect(progress, [1]);
    expect(requests.keys, [0, 1, 2, 3, 4]);
    requests[1]!.complete(1);
    await Future<void>.delayed(Duration.zero);
    expect(progress, [1, 2, 3, 4]);
    expect(requests.keys, [0, 1, 2, 3, 4, 5]);
    requests[5]!.complete(5);
    requests[4]!.complete(4);
    await transfer;
    expect(progress, [1, 2, 3, 4, 5, 6]);
  });

  test('出错时先收完在途回执，再让调用方取消传输', () async {
    final requests = <int, Completer<int>>{};
    final progress = <int>[];
    var finished = false;
    final transfer = transferInWindows<int>(
      total: 4,
      chunk: 1,
      window: 3,
      request: (offset, _) => (requests[offset] = Completer<int>()).future,
      accept: (_, end) => progress.add(end),
    ).whenComplete(() => finished = true);
    final result = expectLater(transfer, throwsStateError);
    requests[0]!.complete(0);
    requests[1]!.completeError(StateError('write failed'));
    await Future<void>.delayed(Duration.zero);
    expect(progress, [1]);
    expect(finished, isFalse);
    requests[2]!.complete(2);
    requests[3]!.complete(3);
    await result;
    expect(requests.keys, [0, 1, 2, 3]);
  });
}
