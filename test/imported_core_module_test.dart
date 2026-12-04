import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chaos_bandpack/pack/imported_core_module.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List package([Map<String, Object> overrides = const {}]) {
  final image = [0x7f, 0x45, 0x4c, 0x46, 0x01];
  final manifest = utf8.encode(jsonEncode({
    'id': 'cube_sample',
    'name': 'Cube 示例',
    'version': '0.1.0',
    'target_id': 'p67-3.101.043',
    'ap_sha256': 'a' * 64,
    'sdk_abi': 2,
    'size_bytes': image.length,
    'sha256': sha256.convert(image).toString(),
    ...overrides,
  }));
  final header = ByteData(8)..setUint32(0, 0x43484d31);
  header.setUint32(4, manifest.length, Endian.little);
  return Uint8List.fromList(
      [...header.buffer.asUint8List(), ...manifest, ...image]);
}

void main() {
  test('decode checks target, ABI, file identity and contents', () {
    final bytes = package();
    final pack = ImportedCoreModule.decode(bytes);
    expect(pack.artifact.id, 'cube_sample');
    expect(pack.artifact.name, 'Cube 示例');
    expect(pack.artifact.inbox, '/data/chaos/p2-cube_sample.ko.incoming');
    expect(pack.artifact.version, '0.1.0');
    expect(pack.image(), [0x7f, 0x45, 0x4c, 0x46, 1]);
    for (final overrides in [
      {'target_id': 'n67-3.1.190'},
      {'sdk_abi': 1},
      {'id': '../cube_sample'},
      {'size_bytes': 100},
      {'sha256': 'b' * 64},
    ]) {
      expect(() => ImportedCoreModule.decode(package(overrides)),
          throwsFormatException);
    }
    bytes[bytes.length - 1] = 0;
    expect(() => ImportedCoreModule.decode(bytes), throwsFormatException);
  });

  test('imports survive reopening the phone store and replace the same ID',
      () async {
    final cache =
        await Directory.systemTemp.createTemp('chaos-module-store-test-');
    addTearDown(() => cache.delete(recursive: true));
    final store = ImportedModuleStore(cache);
    final bytes = package();
    final imported = await ImportedCoreModule.read(Stream.fromIterable([
      Uint8List.sublistView(bytes, 0, 8),
      Uint8List.sublistView(bytes, 8),
    ]));
    await store.save(imported);
    await store.save(ImportedCoreModule.decode(package({'version': '0.1.1'})));
    final loaded = await ImportedModuleStore(cache).load();
    expect(loaded.single.artifact.version, '0.1.1');
    expect(await cache.list().length, 1);
    expect(loaded.single.image(), imported.image());
    await store.remove(loaded.single.artifact);
    expect(await store.load(), isEmpty);
  });

  test('accepts the package emitted by the Cube compiler', () async {
    const path = String.fromEnvironment('CHAOS_CUBE_TEST_PACKAGE');
    if (path.isEmpty) return;
    final pack = await ImportedCoreModule.read(File(path).openRead());
    expect(pack.artifact.id, 'cube_sample');
    expect(pack.image().sublist(0, 4), [0x7f, 0x45, 0x4c, 0x46]);
  });
}
