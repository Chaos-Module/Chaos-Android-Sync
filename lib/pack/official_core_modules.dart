import 'package:flutter/services.dart';

import '../chaos/core_module_delivery.dart';

abstract final class OfficialCoreModules {
  static const _directory = 'assets/core_modules';

  static Future<CoreModuleCatalog> load() async =>
      CoreModuleCatalog.fromBuildReport(
        await rootBundle.loadString('$_directory/build-report.json'),
      );

  static Future<Uint8List> readImage(CoreModuleArtifact module) async {
    final bytes = await rootBundle.load('$_directory/${module.filename}');
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  }
}
