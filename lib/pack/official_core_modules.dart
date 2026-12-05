import 'package:flutter/services.dart';

import '../chaos/core_module_delivery.dart';
import 'imported_core_module.dart';

abstract final class OfficialCoreModules {
  static const _directory = 'assets/core_modules';

  static Future<Map<String, CoreModuleArtifact>> load(
      WatchModuleCatalog? watch) async {
    if (watch?.cube != true) {
      return CoreModuleCatalog.fromBuildReport(
        await rootBundle.loadString('$_directory/build-report.json'),
      ).modules;
    }
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    final modules = <String, CoreModuleArtifact>{};
    for (final path in assets.listAssets()) {
      if (!path.startsWith('$_directory/${watch!.target}-') ||
          !path.endsWith('.cube')) continue;
      final data = await rootBundle.load(path);
      final module = ImportedCoreModule.decode(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes))
          .artifact;
      if (watch.approves(module)) modules[module.id] = module;
    }
    return modules;
  }

  static Future<Uint8List> readImage(CoreModuleArtifact module) async {
    final filename =
        module.cube ? '${module.target}-${module.filename}' : module.filename;
    final bytes = await rootBundle.load('$_directory/$filename');
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  }
}
