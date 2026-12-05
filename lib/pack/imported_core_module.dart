import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../chaos/core_module_delivery.dart';

const _maxManifestBytes = 4096;
const _headerSize = 8;
const _packageLimit = coreModuleImageLimit + _maxManifestBytes + _headerSize;
const _extension = '.chaos-module';
const _cubeExtension = '.cube';

class ImportedCoreModule {
  ImportedCoreModule._(this.artifact, this._wire, this._imageOffset);

  factory ImportedCoreModule.decode(Uint8List bytes) {
    if (bytes.length >= 4 &&
        ByteData.sublistView(bytes).getUint32(0) == 0x504b0304) {
      return _decodeCube(bytes);
    }
    if (bytes.length <= _headerSize ||
        bytes.length > _packageLimit ||
        ByteData.sublistView(bytes).getUint32(0) != 0x43484d31) {
      throw const FormatException('请选择 Cube 生成的 Chaos 模块包。');
    }
    final size = ByteData.sublistView(bytes).getUint32(4, Endian.little);
    final imageOffset = _headerSize + size;
    if (size == 0 || size > _maxManifestBytes || imageOffset >= bytes.length) {
      throw const FormatException('模块包清单长度无效。');
    }
    final Object? manifest;
    try {
      manifest = jsonDecode(
          utf8.decode(Uint8List.sublistView(bytes, _headerSize, imageOffset)));
    } on FormatException {
      throw const FormatException('模块包清单无法读取。');
    }
    final artifact = CoreModuleArtifact.fromPackageManifest(manifest);
    final image = Uint8List.sublistView(bytes, imageOffset);
    if (artifact.size != image.length ||
        artifact.digest != sha256.convert(image).toString()) {
      throw const FormatException('模块包的文件长度或 SHA-256 不匹配。');
    }
    return ImportedCoreModule._(
        artifact, Uint8List.fromList(bytes), imageOffset);
  }

  static ImportedCoreModule _decodeCube(Uint8List bytes) {
    const invalid = FormatException('Cube 包清单或 ZIP 格式无效。');
    if (bytes.length < 22 || bytes.length > cubePackageLimit) throw invalid;
    final zip = ByteData.sublistView(bytes);
    final footer = bytes.length - 22;
    if (zip.getUint32(footer, Endian.little) != 0x06054b50 ||
        zip.getUint16(footer + 20, Endian.little) != 0) throw invalid;
    final end = zip.getUint32(footer + 16, Endian.little);
    if (end > footer ||
        end + zip.getUint32(footer + 12, Endian.little) != footer)
      throw invalid;
    Uint8List? manifest;
    for (var offset = 0; offset < end;) {
      if (offset + 30 > end ||
          zip.getUint32(offset, Endian.little) != 0x04034b50 ||
          zip.getUint16(offset + 6, Endian.little) & ~0x800 != 0 ||
          zip.getUint16(offset + 8, Endian.little) != 0 ||
          zip.getUint16(offset + 28, Endian.little) != 0) throw invalid;
      final size = zip.getUint32(offset + 18, Endian.little);
      final nameStart = offset + 30;
      final payload = nameStart + zip.getUint16(offset + 26, Endian.little);
      final next = payload + size;
      if (next > end || size != zip.getUint32(offset + 22, Endian.little))
        throw invalid;
      final name =
          utf8.decode(Uint8List.sublistView(bytes, nameStart, payload));
      if (name == 'manifest.cbm') {
        if (manifest != null || (size != 256 && size != 288)) throw invalid;
        manifest = Uint8List.sublistView(bytes, payload, next);
      }
      offset = next;
    }
    if (manifest == null) throw invalid;
    final fields = ByteData.sublistView(manifest);
    if (fields.getUint32(0) != 0x43424d31 ||
        fields.getUint16(4, Endian.little) != 1 ||
        fields.getUint16(6, Endian.little) != 1 ||
        fields.getUint32(8, Endian.little) == 0 ||
        fields.getUint32(12, Endian.little) != 1) throw invalid;
    String field(int start, int size) {
      final value = Uint8List.sublistView(manifest!, start, start + size);
      final end = value.indexOf(0);
      if (end <= 0 || value.skip(end).any((byte) => byte != 0)) throw invalid;
      return utf8.decode(value.sublist(0, end));
    }

    final ap = manifest
        .sublist(16, 48)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final artifact = CoreModuleArtifact.cube(
        id: field(48, 32),
        title: field(80, 64),
        version: field(144, 16),
        target: field(160, 32),
        ap: ap,
        size: bytes.length,
        digest: sha256.convert(bytes).toString());
    return ImportedCoreModule._(artifact, Uint8List.fromList(bytes), 0);
  }

  static Future<ImportedCoreModule> read(Stream<List<int>> chunks) async {
    final bytes = BytesBuilder();
    await for (final chunk in chunks) {
      if (bytes.length + chunk.length > cubePackageLimit) {
        throw const FormatException('模块包超过 4 MiB。');
      }
      bytes.add(chunk);
    }
    return ImportedCoreModule.decode(bytes.takeBytes());
  }

  final CoreModuleArtifact artifact;
  final Uint8List _wire;
  final int _imageOffset;

  Uint8List image() =>
      Uint8List.fromList(Uint8List.sublistView(_wire, _imageOffset));
}

class ImportedModuleStore {
  const ImportedModuleStore(this.directory);

  static const _documents = MethodChannel('com.chaosstudio.sync/documents');
  static const maxModules = 24;
  final Directory directory;

  static Future<ImportedModuleStore> open() async {
    final path = await _documents.invokeMethod<String>('moduleStorePath');
    if (path == null) throw StateError('无法打开手机模块库。');
    return ImportedModuleStore(Directory(path));
  }

  Future<List<ImportedCoreModule>> load() async {
    final modules = <ImportedCoreModule>[];
    if (!await directory.exists()) return modules;
    await for (final file in directory.list(followLinks: false)) {
      if (file is! File ||
          !(file.path.endsWith(_extension) ||
              file.path.endsWith(_cubeExtension))) continue;
      try {
        modules.add(await ImportedCoreModule.read(file.openRead()));
      } on FormatException {
        // A corrupted local copy can be restored by importing the package again.
      }
      if (modules.length == maxModules) break;
    }
    modules.sort((a, b) => a.artifact.id.compareTo(b.artifact.id));
    return modules;
  }

  Future<void> save(ImportedCoreModule module) async {
    await directory.create(recursive: true);
    final destination = _file(module.artifact);
    if (!await destination.exists() && (await load()).length >= maxModules) {
      throw StateError('手机模块库已达到 $maxModules 个模块的上限。');
    }
    final stage = await directory.createTemp('incoming-');
    final file = File('${stage.path}${Platform.pathSeparator}module');
    try {
      await file.writeAsBytes(module._wire, flush: true);
      await file.rename(destination.path);
    } finally {
      if (await file.exists()) await file.delete();
      await stage.delete();
    }
  }

  Future<void> remove(CoreModuleArtifact module) async {
    final file = _file(module);
    if (await file.exists()) await file.delete();
  }

  File _file(CoreModuleArtifact module) {
    final filename = module.cube
        ? '${module.target}-${module.id}$_cubeExtension'
        : '${module.id}$_extension';
    return File('${directory.path}${Platform.pathSeparator}$filename');
  }
}
