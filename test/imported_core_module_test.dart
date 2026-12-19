import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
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

  test('stores native Cube archives for each target by the complete digest',
      () async {
    final cache = await Directory.systemTemp.createTemp('chaos-cube-test-');
    addTearDown(() => cache.delete(recursive: true));
    final store = ImportedModuleStore(cache);
    for (final (target, coreTarget) in [
      ('band10pro-3.101.043', 'p67-3.101.043'),
      ('band9pro-3.1.190', 'n67-3.1.190'),
    ]) {
      final manifest = ByteData(256)
        ..setUint32(0, 0x43424d31)
        ..setUint16(4, 1, Endian.little)
        ..setUint16(6, 1, Endian.little)
        ..setUint32(8, 1, Endian.little)
        ..setUint32(12, 1, Endian.little);
      final fields = manifest.buffer.asUint8List()..fillRange(16, 48, 0xab);
      for (final (offset, value) in [
        (48, 'sample'),
        (80, '示例模块'),
        (144, '1.0.0'),
        (160, target),
      ]) {
        fields.setAll(offset, utf8.encode(value));
      }
      final archive = Archive()
        ..addFile(ArchiveFile('manifest.cbm', fields.length, fields)
          ..compress = false);
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
      final imported = ImportedCoreModule.decode(bytes);
      expect(imported.artifact.cube, isTrue);
      expect(imported.artifact.target, coreTarget);
      expect(imported.artifact.name, '示例模块');
      expect(imported.artifact.digest, sha256.convert(bytes).toString());
      expect(imported.image(), bytes);
      expect(
          () => ImportedCoreModule.decode(bytes.sublist(0, bytes.length - 1)),
          throwsFormatException);
      await store.save(imported);
    }
    expect((await store.load()).map((module) => module.artifact.target),
        unorderedEquals(['p67-3.101.043', 'n67-3.1.190']));
  });

  test('reads real approved Cube artifacts when supplied', () async {
    for (final (path, target) in [
      (const String.fromEnvironment('CHAOS_CUBE_P67_PACKAGE'), 'p67-3.101.043'),
      (const String.fromEnvironment('CHAOS_CUBE_N67_PACKAGE'), 'n67-3.1.190'),
    ]) {
      if (path.isEmpty) continue;
      final file = File(path);
      final imported = await ImportedCoreModule.read(file.openRead());
      expect(imported.artifact.id, 'file_management');
      expect(imported.artifact.target, target);
      final bytes = await file.readAsBytes();
      final metadata = ZipDecoder().decodeBytes(bytes).findFile('manifest.json');
      final version = metadata == null
          ? '0.4.0'
          : jsonDecode(utf8.decode(metadata.content as List<int>))['version'];
      expect(imported.artifact.version, version);
      expect(imported.image(), bytes);
    }
  });
}
