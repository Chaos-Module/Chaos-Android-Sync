import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chaos_bandpack/chaos/core_module_delivery.dart';
import 'package:chaos_bandpack/chaos/file_engine.dart';
import 'package:chaos_bandpack/protocol/cc_client.dart';
import 'package:chaos_bandpack/protocol/frame_link.dart';
import 'package:chaos_bandpack/protocol/ops.dart';
import 'package:flutter_test/flutter_test.dart';

class CoreProcess implements CcTransport {
  CoreProcess(this.process) {
    final framer = FrameLink(_packets.add);
    process.stdout.listen(framer.feed,
        onError: _packets.addError, onDone: _packets.close);
  }

  final Process process;
  final _packets = StreamController<Uint8List>();

  @override
  Stream<Uint8List> get incoming => _packets.stream;

  @override
  Future<void> get closed async {
    await process.exitCode;
  }

  @override
  void send(Uint8List packet) => process.stdin.add(FrameLink.pack(packet));

  @override
  Future<void> close() async {
    await process.stdin.close();
  }
}

void main() {
  final executable = Platform.environment['CHAOS_CORE_CONNECT_EXECUTABLE'];
  test('FileEngine reads and publishes through the Rust Core session',
      () async {
    final process = await Process.start(executable!, []);
    final errors = process.stderr.transform(utf8.decoder).join();
    final transport = CoreProcess(process);
    final client = CcClient(transport);
    addTearDown(() async {
      await client.close();
      process.kill();
    });

    final engine = FileEngine(client);
    expect((await engine.handshake()).chunk, 2048);
    final access = await engine.access();
    expect(access.android && access.granted, isTrue);
    expect(access.allows(CcPerm.read | CcPerm.write | CcPerm.deleteRename),
        isTrue);
    expect(ascii.decode(await engine.readFile('/data/chaos/cube.catalog')),
        startsWith('chaos-cube 1 p67-3.101.043 '));
    await expectLater(
      engine.stat('/data/chaos/settings.cfg'),
      throwsA(isA<CcException>()
          .having((error) => error.status, 'status', CcStatus.access)),
    );
    const destination = '/data/chaos/cube-sample.incoming';
    const temporary = '$destination.0123456789abcdef';
    await engine.writeFile(
        temporary, Uint8List.fromList(ascii.encode('123456789')),
        overwrite: false);
    await engine.rename(temporary, destination);
    await client.close();
    expect(await process.exitCode, 0, reason: await errors);
  },
      skip: executable == null
          ? 'Core host session executable was not supplied'
          : false);

  test('only a read is needed to display the Rust Core status snapshot',
      () async {
    final process = await Process.start(executable!, ['--read-only']);
    final errors = process.stderr.transform(utf8.decoder).join();
    final client = CcClient(CoreProcess(process));
    addTearDown(() async {
      await client.close();
      process.kill();
    });
    final engine = FileEngine(client);
    await engine.handshake();
    final access = await engine.access();
    expect(access.granted, isTrue);
    expect(access.mask, CcPerm.read);
    final delivery = CoreModuleDelivery.forEngine(engine);
    final watch = await delivery.watchCatalog(readOnly: true);
    expect(watch?.moduleIds, ['sample']);
    expect(await delivery.statuses(), {'sample': CoreModuleState.active});
    expect((await delivery.status('sample')).state, CoreModuleState.active);
    await expectLater(delivery.disable('sample'), throwsStateError);
    await expectLater(
      engine.writeFile('/data/chaos/cube.status.request.0123456789abcdef',
          Uint8List.fromList(ascii.encode('0123456789abcdef\n')),
          overwrite: false),
      throwsA(isA<CcException>()
          .having((error) => error.status, 'status', CcStatus.access)),
    );
    await client.close();
    expect(await process.exitCode, 0, reason: await errors);
  },
      skip: executable == null
          ? 'Core host session executable was not supplied'
          : false);
}
