import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chaos_bandpack/chaos/core_module_delivery.dart';
import 'package:chaos_bandpack/chaos/file_engine.dart';
import 'package:chaos_bandpack/pack/official_core_modules.dart';
import 'package:chaos_bandpack/protocol/cc_client.dart';
import 'package:chaos_bandpack/protocol/frame_link.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_device.dart';

const request = '/data/chaos/p2.request';
const result = '/data/chaos/p2.result';
const inbox = '/data/chaos/p2-file_management.ko.incoming';
const deployed = '/data/chaos/p2-file_management.ko';
final image = Uint8List.fromList([1, 2, 3, 4]);

String buildReport({String inboxPath = inbox}) => jsonEncode({
      'target_id': 'p67-3.101.043',
      'p2_probe': {
        'protocol': 1,
        'ap_sha256': 'a' * 64,
        'request': request,
        'result': result,
        'catalog': '/data/chaos/p2.catalog',
        'modules': [
          {
            'id': 'file_management',
            'artifact': 'p2-file_management.ko',
            'inbox': inboxPath,
            'size_bytes': image.length,
            'sha256': sha256.convert(image).toString(),
            'sdk_abi': 2,
          },
        ],
      },
    });

Future<({FakeDevice device, CoreModuleDelivery delivery})> connect() async {
  final (phone, watch) = LoopbackTransport.pair();
  final client = CcClient(phone);
  final device = FakeDevice(watch);
  addTearDown(() async {
    await client.close();
    await device.dispose();
  });
  final engine = FileEngine(client);
  await engine.handshake();
  return (device: device, delivery: CoreModuleDelivery.forEngine(engine));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final module = CoreModuleCatalog.fromBuildReport(buildReport())
      .modules['file_management']!;

  test('rejects a catalog that redirects the upload path', () {
    expect(
      () => CoreModuleCatalog.fromBuildReport(
          buildReport(inboxPath: '/data/notes')),
      throwsFormatException,
    );
  });

  test('queries all module states with one revision-2 command', () async {
    final (device: device, delivery: delivery) = await connect();
    final catalog = CoreModuleCatalog.fromBuildReport(buildReport());
    device.files['/data/chaos/p2.catalog'] = Uint8List.fromList(ascii.encode(
      'chaos-core 2 p67-3.101.043 ${catalog.apSha256}\nfile_management ${module.digest}\n',
    ));
    final watch = await delivery.watchCatalog();
    expect(watch?.supportsBatchStatus, isTrue);
    expect(watch?.approves(module), isTrue);
    expect(watch?.moduleIds, ['file_management']);
    var commands = 0;
    device.onFileRenamed = (path) {
      final parts = ascii.decode(device.files.remove(path)!).trim().split(' ');
      expect(parts.sublist(1), ['status', '*']);
      commands++;
      device.files[result] = Uint8List.fromList(ascii.encode(
        '${parts[0]} * statuses\nfile_management disabled\ncube_sample active\n',
      ));
    };
    expect(await delivery.statuses(), {
      'file_management': CoreModuleState.disabled,
      'cube_sample': CoreModuleState.active,
    });
    expect(commands, 1);
  });

  test('bundled assets contain the approved file-management image', () async {
    final bundled = await OfficialCoreModules.load();
    expect(bundled.modules.keys, ['file_management']);
    final artifact = bundled.modules['file_management']!;
    final bytes = await OfficialCoreModules.readImage(artifact);
    expect(bytes.length, artifact.size);
    expect(sha256.convert(bytes).toString(), artifact.digest);
  });

  test('reads the device catalog without publishing an operation', () async {
    final (device: device, delivery: delivery) = await connect();
    final catalog = CoreModuleCatalog.fromBuildReport(buildReport());
    expect(await delivery.matchingModules(catalog), isEmpty);
    const path = '/data/chaos/p2.catalog';
    final header = 'chaos-core 1 p67-3.101.043 ${catalog.apSha256}\n';
    device.files[path] = Uint8List.fromList(
        ascii.encode('${header}file_management ${'b' * 64}\n'));
    expect(await delivery.matchingModules(catalog), isEmpty);
    device.files[path] = Uint8List.fromList(
        ascii.encode('${header}file_management ${module.digest}\n'));
    expect(await delivery.matchingModules(catalog), {'file_management'});
    expect(device.files.containsKey(request), isFalse);
  });

  test('checks Core status, sends bytes, stops, and uploads again', () async {
    final (device: device, delivery: delivery) = await connect();
    final actions = <String>[];
    device.files['/data/notes.txt'] = Uint8List.fromList([7]);
    device.onFileRenamed = (path) {
      expect(path, request);
      final [token, action, id] =
          ascii.decode(device.files.remove(path)!).trim().split(' ');
      expect(token, matches(r'^[0-9a-f]{16}$'));
      expect(id, module.id);
      actions.add(action);
      var preview = '';
      if (action == 'enable') {
        final uploaded = device.files.remove(inbox);
        expect(uploaded, image);
        device.files[deployed] = uploaded!;
        preview = '/data\nnotes.txt';
      } else if (action == 'disable') {
        device.files.remove(deployed);
      }
      final state = device.files.containsKey(deployed) ? 'active' : 'disabled';
      device.files[result] =
          Uint8List.fromList(utf8.encode('$token $id $state\n$preview'));
    };

    final sizes = <(int, int)>[];
    final first = await delivery.enable(module, image,
        onProgress: (done, total) => sizes.add((done, total)));
    expect(first.state, CoreModuleState.active);
    expect(first.preview, '/data\nnotes.txt');
    expect(sizes, [(4, 4)]);
    expect((await delivery.disable(module.id)).state, CoreModuleState.disabled);
    expect(device.files[deployed], isNull);
    expect(device.files['/data/notes.txt'], [7]);
    expect(
        (await delivery.enable(module, image)).state, CoreModuleState.active);
    expect(actions, ['status', 'enable', 'disable', 'status', 'enable']);
    expect(device.files.keys.where((path) => path.startsWith('$request.')),
        isEmpty);
  });

  test('rejects a modified image before transport', () async {
    final (device: device, delivery: delivery) = await connect();
    device.ops.clear();
    await expectLater(delivery.enable(module, Uint8List.fromList([1, 2, 3, 5])),
        throwsFormatException);
    expect(device.ops, isEmpty);
  });

  test('rejects instruction delimiters in an ID before transport', () async {
    final (device: device, delivery: delivery) = await connect();
    device.ops.clear();
    await expectLater(delivery.status('*'), throwsFormatException);
    await expectLater(delivery.disable('cube_sample\n'), throwsFormatException);
    expect(device.ops, isEmpty);
  });

  test('ignores a stale response and serializes access to the mailbox',
      () async {
    final (device: device, delivery: delivery) = await connect();
    device.files[result] = Uint8List.fromList(
        ascii.encode('0000000000000000 file_management active\n'));
    final waiting =
        delivery.status(module.id, timeout: const Duration(milliseconds: 80));
    final timeout = expectLater(waiting, throwsA(isA<TimeoutException>()));
    await expectLater(delivery.disable(module.id), throwsStateError);
    await timeout;
    expect(device.files.containsKey(request), isTrue);
    final original = device.files[request]!;
    await expectLater(delivery.disable(module.id), throwsStateError);
    expect(device.files[request], original);
  });
}
