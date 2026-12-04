import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_mingcute/flutter_mingcute.dart';

import '../theme/apple_palette.dart';

/// 图标的含义与纸片风格字形。Apple 风格的对应字形由 [AppIcon] 选择。
abstract final class AppIcons {
  // 底栏与页面导航
  static const IconData home = MingCuteIcons.home1Line;
  static const IconData homeActive = MingCuteIcons.home1Fill;
  static const IconData font = MingCuteIcons.fontLine;
  static const IconData fontActive = MingCuteIcons.fontFill;
  // 图标制作: 用 2x2 格子加号, 读作「一排排图标槽, 再添一个」。
  // App Store 那枚 A 标是苹果的商号形状, 放在自己的制作页上既不对题也容易被误认。
  static const IconData iconPack = MingCuteIcons.grid2x2PlusLine;
  static const IconData iconPackActive = MingCuteIcons.grid2x2PlusFill;
  static const IconData device = MingCuteIcons.bluetoothLine;
  static const IconData deviceActive = MingCuteIcons.bluetoothFill;
  static const IconData settings = MingCuteIcons.settings2Line;
  static const IconData settingsActive = MingCuteIcons.settings2Fill;
  // 二级页左上角的返回。MingCute 没有 chevronLeft, 单向箭头就是 arrowLeft。
  static const IconData back = MingCuteIcons.arrowLeftLine;
  // 资源商店: 用购物袋。原来的店招轮廓(storeLine)在小尺寸下像一顶帽子,
  // 底栏里看不出是"买东西的地方"; 购物袋的提手一压就认出来了。
  static const IconData store = MingCuteIcons.shoppingBag2Line;
  static const IconData storeActive = MingCuteIcons.shoppingBag2Fill;

  // 连接与传输
  static const IconData linked = MingCuteIcons.bluetoothConnectedLine;
  static const IconData unlinked = MingCuteIcons.unlinkLine;
  static const IconData transfer = MingCuteIcons.transferLine;
  static const IconData refresh = MingCuteIcons.refresh2Line;

  /// 主动搜附近设备。与 [refresh](重读已配对列表)不是一回事, 所以分开两枚。
  static const IconData search = MingCuteIcons.searchLine;
  static const IconData send = MingCuteIcons.sendLine;
  static const IconData download = MingCuteIcons.downloadLine;
  static const IconData upload = MingCuteIcons.uploadLine;

  // 文件与工程
  static const IconData openProject = MingCuteIcons.folderOpenLine;
  static const IconData saveProject = MingCuteIcons.save2Line;
  static const IconData file = MingCuteIcons.fileLine;
  static const IconData folder = MingCuteIcons.folderLine;

  // 制作页
  // 生成包: 用 packageLine, 因为这个按钮的产物就是一个 .bin 包。
  // 原来的魔棒读作「AI 一键生成」, 和这里点一下真的在子集化/编码不是一回事。
  static const IconData build = MingCuteIcons.packageLine;
  static const IconData pickImage = MingCuteIcons.imagePlusLine;
  static const IconData pickFont = MingCuteIcons.fontLine;
  static const IconData slots = MingCuteIcons.layoutGridLine;
  static const IconData add = MingCuteIcons.addLine;
  static const IconData clear = MingCuteIcons.closeCircleLine;
  static const IconData forward = MingCuteIcons.arrowRightLine;
  static const IconData chevronRight = MingCuteIcons.rightLine;

  // 动图预览: 播放/暂停用同一套圆形图标, 只是换字重。
  static const IconData play = MingCuteIcons.playLine;
  static const IconData pause = MingCuteIcons.pauseLine;

  // 状态
  static const IconData ok = MingCuteIcons.checkCircleLine;
  static const IconData selected = MingCuteIcons.checkCircleFill;
  static const IconData unselected = MingCuteIcons.roundLine;
  static const IconData info = MingCuteIcons.informationLine;
  static const IconData warn = MingCuteIcons.alertLine;
  static const IconData error = MingCuteIcons.closeCircleLine;
}

class AppIcon extends StatelessWidget {
  const AppIcon(this.icon,
      {this.size, this.color, this.textDirection, super.key});

  final IconData icon;
  final double? size;
  final Color? color;
  final TextDirection? textDirection;

  static final _appleSymbols = <IconData, IconData>{
    AppIcons.home: CupertinoIcons.house,
    AppIcons.homeActive: CupertinoIcons.house_fill,
    AppIcons.font: CupertinoIcons.textformat,
    AppIcons.fontActive: CupertinoIcons.textformat,
    AppIcons.iconPack: CupertinoIcons.rectangle_grid_2x2,
    AppIcons.iconPackActive: CupertinoIcons.square_grid_2x2_fill,
    AppIcons.device: CupertinoIcons.bluetooth,
    AppIcons.deviceActive: CupertinoIcons.bluetooth,
    AppIcons.settings: CupertinoIcons.gear_alt,
    AppIcons.settingsActive: CupertinoIcons.gear_alt_fill,
    AppIcons.store: CupertinoIcons.bag,
    AppIcons.storeActive: CupertinoIcons.bag_fill,
    AppIcons.back: CupertinoIcons.chevron_back,
    AppIcons.linked: CupertinoIcons.link_circle,
    AppIcons.unlinked: CupertinoIcons.bolt_slash,
    AppIcons.transfer: CupertinoIcons.arrow_right_arrow_left,
    AppIcons.refresh: CupertinoIcons.arrow_clockwise,
    AppIcons.search: CupertinoIcons.search,
    AppIcons.send: CupertinoIcons.paperplane,
    AppIcons.download: CupertinoIcons.tray_arrow_down,
    AppIcons.upload: CupertinoIcons.tray_arrow_up,
    AppIcons.openProject: CupertinoIcons.folder_open,
    AppIcons.saveProject: CupertinoIcons.square_arrow_down,
    AppIcons.file: CupertinoIcons.doc,
    AppIcons.folder: CupertinoIcons.folder,
    AppIcons.build: CupertinoIcons.archivebox,
    AppIcons.pickImage: CupertinoIcons.photo_on_rectangle,
    AppIcons.slots: CupertinoIcons.rectangle_grid_2x2,
    AppIcons.add: CupertinoIcons.plus,
    AppIcons.clear: CupertinoIcons.xmark_circle,
    AppIcons.forward: CupertinoIcons.arrow_right,
    AppIcons.chevronRight: CupertinoIcons.chevron_forward,
    AppIcons.play: CupertinoIcons.play,
    AppIcons.pause: CupertinoIcons.pause,
    AppIcons.ok: CupertinoIcons.checkmark_circle,
    AppIcons.selected: CupertinoIcons.check_mark_circled_solid,
    AppIcons.unselected: CupertinoIcons.circle,
    AppIcons.info: CupertinoIcons.info_circle,
    AppIcons.warn: CupertinoIcons.exclamationmark_triangle,
    Icons.file_open_outlined: CupertinoIcons.folder_badge_plus,
    Icons.description_outlined: CupertinoIcons.doc_text,
    Icons.delete_outline: CupertinoIcons.trash,
    Icons.delete_outline_rounded: CupertinoIcons.trash,
    Icons.edit_outlined: CupertinoIcons.pencil,
    Icons.more_horiz_rounded: CupertinoIcons.ellipsis,
    Icons.arrow_upward_rounded: CupertinoIcons.arrow_up,
    Icons.stop_circle_outlined: CupertinoIcons.stop_circle,
    Icons.bluetooth: CupertinoIcons.bluetooth,
    Icons.bluetooth_connected: CupertinoIcons.bluetooth,
  };

  @override
  Widget build(BuildContext context) => Icon(
        ApplePalette.isActive(context) ? _appleSymbols[icon] ?? icon : icon,
        size: size,
        color: color,
        textDirection: textDirection,
      );
}
