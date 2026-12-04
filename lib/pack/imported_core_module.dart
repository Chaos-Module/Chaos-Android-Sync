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

class ImportedCoreModule {
  ImportedCoreModule._(this.artifact, this._wire, this._imageOffset);

  factory ImportedCoreModule.decode(Uint8List bytes) {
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

  static Future<ImportedCoreModule> read(Stream<List<int>> chunks) async {
    final bytes = BytesBuilder();
    await for (final chunk in chunks) {
      if (bytes.length + chunk.length > _packageLimit) {
        throw const FormatException('模块包超过 1 MiB 的映像上限。');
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

  static const _documents = MethodChannel('com.chaos.chaos_bandpack/documents');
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
      if (file is! File || !file.path.endsWith(_extension)) continue;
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

  File _file(CoreModuleArtifact module) =>
      File('${directory.path}${Platform.pathSeparator}${module.id}$_extension');
}
