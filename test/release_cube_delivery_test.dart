import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chaos_bandpack/chaos/core_module_delivery.dart';
import 'package:chaos_bandpack/pack/imported_core_module.dart';
import 'package:chaos_bandpack/pack/official_core_modules.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_module_delivery_test.dart' show connect;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final reportPath = Platform.environment['CHAOS_CORE_RELEASE_REPORT'];

  test('approved release Cubes import, transfer and stop over CCN1', () async {
    final report = jsonDecode(await File(reportPath!).readAsString());
    final intake = report['cube_intake'];
    final packages = {
      for (final item in intake['packages']) item['id'] as String: item,
    };
    final digests = {
      for (final entry in packages.entries)
        entry.key: entry.value['package_sha256'],
      for (final item in intake['detached'] ?? [])
        item['id'] as String: item['catalog_sha256'],
    };
    final (device: device, delivery: delivery) = await connect();
    void put(String path, String text) {
      device.files[path] = Uint8List.fromList(ascii.encode(text));
    }

    final header =
        'chaos-cube 1 ${report['target_id']} ${report['firmware_ap_sha256']}';
    put(intake['catalog'],
        '$header\n${digests.entries.map((e) => '${e.key} ${e.value}\n').join()}');
    final states = {for (final id in digests.keys) id: 'disabled'};
    final tokens = <String>{};
    final uploaded = <String>{};
    final active = <String>{};
    device.onFileRenamed = (path) {
      final bytes = device.files.remove(path)!;
      if (path.endsWith('.incoming')) {
        final id =
            packages.entries.singleWhere((e) => e.value['inbox'] == path).key;
        expect(sha256.convert(bytes).toString(), digests[id]);
        expect(uploaded.add(id), isTrue);
        return;
      }
      final token = ascii.decode(bytes).trim();
      expect(tokens.add(token), isTrue);
      expect(token, matches(r'^[0-9a-f]{16}$'));
      if (path == intake['status_request']) {
        final rows = states.entries.map((e) => '${e.key} ${e.value}\n').join();
        put(intake['status_reply'], 'chaos-cube-status 1 $token\n$rows');
        return;
      }
      final start = path.endsWith('.load');
      final field = start ? 'load_request' : 'disable_request';
      final id =
          packages.entries.singleWhere((e) => e.value[field] == path).key;
      if (start && !uploaded.contains(id)) {
        // Little must request an archive before any attempt to execute it.
        put('/data/chaos/cube-$id.load.state', '$token delivery_required\n');
        return;
      }
      expect(uploaded.contains(id), isTrue);
      expect(start ? active.add(id) : active.remove(id), isTrue);
      if (!start) expect(uploaded.remove(id), isTrue);
      states[id] = start ? 'active' : 'disabled';
      // The public CCN1 mailbox maps to a private deployment directory on Core.
      put('/data/chaos/cube-$id.load.state', '$token ${states[id]}\n');
    };
    final watch = (await delivery.watchCatalog())!;
    expect(watch.moduleIds, orderedEquals(digests.keys));
    final official = await OfficialCoreModules.load(watch);
    expect(official.keys, unorderedEquals(packages.keys));
    expect((await delivery.statuses()).length, digests.length);
    for (final module in official.values) {
      final bytes = await OfficialCoreModules.readImage(module);
      final decoded = await ImportedCoreModule.read(Stream.value(bytes));
      expect(watch.approves(decoded.artifact), isTrue);
      expect(module.version, packages[module.id]['version']);
      expect(module.name, packages[module.id]['name']);
      var sent = 0;
      final reply =
          await delivery.enable(module, bytes, onProgress: (n, total) {
        expect(total, module.size);
        expect(n, greaterThanOrEqualTo(sent));
        sent = n;
      });
      expect(sent, module.size);
      expect(reply.state, CoreModuleState.active);
    }
    expect(active, unorderedEquals(packages.keys));
    for (final id in packages.keys) {
      expect((await delivery.disable(id)).state, CoreModuleState.disabled);
    }
    expect(active, isEmpty);
    expect(uploaded, isEmpty);
    expect((await delivery.statuses()).values,
        everyElement(CoreModuleState.disabled));
    final again = official['file_management'] ?? official.values.first;
    final restored = await delivery.enable(again, await OfficialCoreModules.readImage(again));
    expect(restored.state, CoreModuleState.active);
    expect(uploaded, {again.id});
    expect(active, {again.id});
  },
      skip: reportPath == null
          ? 'Set CHAOS_CORE_RELEASE_REPORT to the full Core build report'
          : false);
}
