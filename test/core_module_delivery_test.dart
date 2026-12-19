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
    final bundled = await OfficialCoreModules.load(null);
    expect(bundled.keys, ['file_management']);
    final artifact = bundled['file_management']!;
    final bytes = await OfficialCoreModules.readImage(artifact);
    expect(bytes.length, artifact.size);
    expect(sha256.convert(bytes).toString(), artifact.digest);
  });

  test('Cube upload waits for its own reply and can resend after stop',
      () async {
    final (device: device, delivery: delivery) = await connect();
    const catalogPath = '/data/chaos/cube.catalog';
    const statusRequest = '/data/chaos/cube.status.request';
    const statusReply = '/data/chaos/cube.status.reply';
    const base = '/data/chaos/cube-file_management';
    const settings = '/data/cube/file_management/settings/test';
    final artifact = CoreModuleArtifact.cube(
      id: 'file_management',
      title: '文件管理',
      version: '0.4.0',
      target: 'band10pro-3.101.043',
      ap: 'a' * 64,
      size: image.length,
      digest: sha256.convert(image).toString(),
    );
    void put(String path, String data) {
      device.files[path] = Uint8List.fromList(ascii.encode(data));
    }

    put(catalogPath,
        'chaos-cube 1 p67-3.101.043 ${artifact.apSha256}\nfile_management ${artifact.digest}\n');
    put(settings, 'keep');
    final actions = <String>[];
    final tokens = <String>{};
    var active = false;
    var uploads = 0;
    device.onFileRenamed = (path) {
      if (path == artifact.inbox) {
        expect(device.files[path], image);
        uploads++;
        return;
      }
      final token = ascii.decode(device.files.remove(path)!).trim();
      expect(token, matches(r'^[0-9a-f]{16}$'));
      expect(tokens.add(token), isTrue);
      final state = active ? 'active' : 'disabled';
      if (path == statusRequest) {
        put(statusReply,
            'chaos-cube-status 1 $token\nfile_management $state\n');
        return;
      }
      actions.add(path);
      if (path == '$base.load') {
        final archive = device.files.remove(artifact.inbox);
        if (archive == null) {
          put('$base.load.state', '$token delivery_required\n');
          return;
        }
        expect(archive, image);
        device.files['$base.cube'] = archive;
        active = true;
      } else {
        expect(path, '$base.stop');
        device.files.remove('$base.cube');
        active = false;
      }
      put('$base.load.state', '0000000000000000 $state\n');
      Timer(const Duration(milliseconds: 20), () {
        final state = active ? 'active' : 'disabled';
        put('$base.load.state', '$token $state\n');
      });
    };

    final watch = await delivery.watchCatalog();
    expect(watch?.cube, isTrue);
    expect(watch?.approves(artifact), isTrue);
    expect(await delivery.statuses(),
        {'file_management': CoreModuleState.disabled});
    final progress = <(int, int)>[];
    expect(
        (await delivery.enable(artifact, image,
                onProgress: (sent, total) => progress.add((sent, total))))
            .state,
        CoreModuleState.active);
    expect(progress, [(4, 4)]);
    expect(
        (await delivery.enable(artifact, image)).state, CoreModuleState.active);
    expect(uploads, 1);
    expect(
        (await delivery.disable(artifact.id)).state, CoreModuleState.disabled);
    expect(device.files['$base.cube'], isNull);
    expect(ascii.decode(device.files[settings]!), 'keep');
    expect(
        (await delivery.enable(artifact, image)).state, CoreModuleState.active);
    expect(uploads, 2);
    expect(actions, ['$base.load', '$base.load', '$base.stop', '$base.load', '$base.load']);
  });

  test('deleted Cube can be restored from the watch without matching local bytes', () async {
    final (device: device, delivery: delivery) = await connect();
    void put(String key, String text) => device.files[key] = Uint8List.fromList(ascii.encode(text));
    put('/data/chaos/cube.catalog',
        'chaos-cube 1 p67-3.101.043 ${'a' * 64}\nbrightness ${'b' * 64}\n');
    var requests = 0;
    device.onFileRenamed = (path) {
      final token = ascii.decode(device.files.remove(path)!).trim();
      requests++;
      if (path == '/data/chaos/cube.status.request') {
        put('/data/chaos/cube.status.reply', 'chaos-cube-status 1 $token\nbrightness disabled\n');
      } else {
        expect(path, '/data/chaos/cube-brightness.load');
        put('$path.state', '$token active\n');
      }
    };
    await delivery.watchCatalog(readOnly: true);
    await expectLater(delivery.restoreCube('brightness'), throwsStateError);
    await delivery.watchCatalog();
    await expectLater(delivery.restoreCube('unknown'), throwsFormatException);
    expect(requests, 0);
    expect((await delivery.restoreCube('brightness')).state, CoreModuleState.active);
    expect(requests, 2);
  });

  test('Cube catalog is read once and the private extension stays read-only',
      () async {
    final (device: device, delivery: delivery) = await connect();
    final payload = sha256.convert(image).toString();
    final extension = CoreModuleArtifact.cube(
        id: 'feature_pack',
        title: '功能扩展包',
        version: '1.0.0',
        target: 'band10pro-3.101.043',
        ap: 'a' * 64,
        size: image.length,
        digest: payload);
    device.files['/data/chaos/cube.catalog'] = Uint8List.fromList(ascii.encode(
      'chaos-cube 1 p67-3.101.043 ${extension.apSha256}\n'
      'feature_pack $payload\n',
    ));
    var writes = 0;
    device.onFileRenamed = (_) => writes++;
    final watch = await delivery.watchCatalog();
    expect(watch!.moduleIds, ['feature_pack']);
    expect(watch.approves(extension), isFalse);
    await expectLater(delivery.disable(extension.id), throwsFormatException);
    await expectLater(delivery.restoreCube(extension.id), throwsFormatException);
    await expectLater(delivery.enable(extension, image), throwsFormatException);
    expect(writes, 0);
  });

  for (final retained in [true, false]) {
    test('watch-retained Cube is checked before upload (present: $retained)',
        () async {
      final (device: device, delivery: delivery) = await connect();
      final artifact = CoreModuleArtifact.cube(
          id: 'keyboard',
          title: '键盘',
          version: '0.5.1',
          target: 'band10pro-3.101.043',
          ap: 'a' * 64,
          size: image.length,
          digest: sha256.convert(image).toString());
      void put(String path, String data) {
        device.files[path] = Uint8List.fromList(ascii.encode(data));
      }

      put('/data/chaos/cube.catalog',
          'chaos-cube 1 p67-3.101.043 ${artifact.apSha256}\nkeyboard ${artifact.digest}\n');
      const base = '/data/chaos/cube-keyboard';
      final commands = <String>[];
      device.onFileRenamed = (path) {
        final data = device.files.remove(path)!;
        commands.add(path);
        if (path == artifact.inbox) {
          expect(data, image);
          return;
        }
        final token = ascii.decode(data).trim();
        if (path == '/data/chaos/cube.status.request') {
          put('/data/chaos/cube.status.reply',
              'chaos-cube-status 1 $token\nkeyboard inactive_with_files\n');
        } else {
          expect(path, '$base.load');
          final state = retained || commands.contains(artifact.inbox)
              ? 'active'
              : 'delivery_required';
          put('$base.load.state', '$token $state\n');
        }
      };
      await delivery.watchCatalog();
      expect(commands, isEmpty);
      expect((await delivery.enable(artifact, image)).state,
          CoreModuleState.active);
      expect(commands, [
        '/data/chaos/cube.status.request',
        '$base.load',
        if (!retained) ...[artifact.inbox, '$base.load'],
      ]);
    });
  }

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
