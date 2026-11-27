import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../icon/device_target.dart';
import '../pack/chaos_plugin_pack.dart';
import '../protocol/cc_client.dart';
import 'delivery.dart';
import 'session.dart';

/// 插件包投递。和美化包共用 0x60..0x66 安装通道，只是 kind 不同。
///
/// 手环收到后落到 /data/chaos/plugins/<id>/，不会碰字体和图标目录，
/// 所以插件装坏了也不会影响已有的美化资源。
abstract final class PluginSync {
  static final _tenProName = RegExp(
    r'^(?:Xiaomi Smart Band|Mi Band|小米(?:智能)?手环)\s*10\s*Pro(?:[\s_-][0-9a-f]{4})?$',
    caseSensitive: false,
  );

  /// 返回不能安装的原因；null 表示可以装。
  static String? unavailableReason(
    ChaosSession session,
    DeviceTarget target,
  ) {
    if (target != DeviceTarget.tenPro) {
      return '插件目前只支持小米手环 10 Pro。';
    }
    if (!session.isReady || session.releasing || session.delivery == null) {
      return '请先在设备页连接手环。';
    }
    final device = session.connected;
    if (device == null || !_tenProName.hasMatch(device.name.trim())) {
      return '当前连接未识别为小米手环 10 Pro，不能安装插件。';
    }
    if (session.hello?.hasDelivery != true || session.hello?.androidCarrier != true) {
      return '手环上的 ChaosConnect 不支持资源安装，无法安装插件。';
    }
    return null;
  }

  /// 这份插件能不能装到当前固件上。机型或固件对不上就直接拒绝，
  /// 而不是装上去再在调用原生接口时崩。
  static String? compatibility(
    PluginPack pack,
    DeviceTarget target,
    String firmware,
  ) {
    final match = pack.targetFor(target, firmware);
    if (match != null) return null;
    final known = pack.targets
        .map((t) => '${t.device.label} $t.firmware')
        .join('、');
    return '这份插件支持的机型是 $known，当前设备是 ${target.label} $firmware。';
  }

  static Future<DeliveryTicket> send(
    ChaosSession session,
    PluginPack pack, {
    DeviceTarget target = DeviceTarget.tenPro,
    String firmware = '3.101.043',
    void Function(int sent, int total)? onProgress,
    void Function(DeliveryTicket)? onState,
  }) async {
    final reason = unavailableReason(session, target) ??
        compatibility(pack, target, firmware);
    if (reason != null) throw PluginPackError(reason);

    final delivery = session.delivery!;
    final access = await session.engine!.access();
    if (!session.isReady || session.releasing || !identical(session.delivery, delivery)) {
      throw const PluginPackError('连接已切换，请确认手环后再安装。');
    }
    if (access.authState == 1) {
      throw const PluginPackError('请先在手环上允许本次连接，再点「安装到手环」。');
    }
    if (!access.granted) {
      throw const PluginPackError('手环尚未授权本次连接，请检查手环上的连接权限。');
    }

    final result = await delivery.upload(
      kind: DeliveryKind.plugin,
      name: pack.name,
      files: pack.files,
      onProgress: onProgress,
      onState: onState,
    );
    if (result.state != DeliveryState.done) {
      throw PluginPackError('手环没有确认安装完成：${DeliveryState.name(result.state)}。');
    }
    return result;
  }

  static String readableError(Object error) {
    if (error is PluginPackError) return error.message;
    if (error is CcException) {
      if (error.detail.isNotEmpty) return error.detail;
      return switch (error.status) {
        0x08 => '手环上的插件槽位已满，先删掉一个再装。',
        0x09 => '手环写入插件文件失败。',
        0x0a => '手环存储空间不足。',
        _ => '手环没有完成安装（${error.statusName}）。',
      };
    }
    return error.toString().replaceFirst('Bad state: ', '');
  }

  static Future<String?> save(PluginPack pack) async {
    final bytes = await compute(_encode, pack);
    final fileName =
        'Chaos-plugin-${pack.id}-${_safeFileStem(pack.name)}.${PluginPack.extension}';
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '保存插件包',
      fileName: fileName,
      type: Platform.isAndroid ? FileType.any : FileType.custom,
      allowedExtensions: Platform.isAndroid ? null : const [PluginPack.extension],
      bytes: bytes,
    );
    if (path != null && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
    return path;
  }

  static Future<({PluginPack pack, String name})?> pick() async {
    final selected = await FilePicker.platform.pickFiles(
      dialogTitle: '打开插件包',
      // Android 的 MIME 映射表不认识 .chx，让它显示全部文件；
      // 魔数、长度、摘要都由解码器自己校验。
      type: Platform.isAndroid ? FileType.any : FileType.custom,
      allowedExtensions: Platform.isAndroid ? null : const [PluginPack.extension],
      withReadStream: true,
    );
    if (selected == null || selected.files.isEmpty) return null;
    final file = selected.files.single;
    if (file.size > PluginPack.maxBytes) {
      throw const PluginPackError('插件包太大，无法打开。');
    }
    final stream = file.readStream ?? (file.path == null ? null : File(file.path!).openRead());
    final bytes = await readBounded(
      stream ?? (throw const PluginPackError('读不到插件包内容。')),
    );
    return (pack: await compute(PluginPack.decode, bytes), name: file.name);
  }

  @visibleForTesting
  static Future<Uint8List> readBounded(Stream<List<int>> stream) async {
    final data = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (chunk.length > PluginPack.maxBytes - data.length) {
        throw const PluginPackError('插件包太大，无法打开。');
      }
      data.add(chunk);
    }
    return data.takeBytes();
  }

  static Uint8List _encode(PluginPack pack) => pack.encode();

  static String _safeFileStem(String name) {
    final safe = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_').trim();
    return safe.replaceFirst(RegExp(r'[ .]+$'), '');
  }
}
