# Chaos Android 同步器

在 Android 上制作字体和图标，保存为 Chaos 专属美化包（`.chp`），
或经 **ChaosConnect v1** 的经典蓝牙直接同步到手环，不必再生成投递表盘。

本仓库从 [chaos-bandpack](https://github.com/WenHuaYiYang/chaos-bandpack) 的 Flutter 同步器迁入，包含 Android 工程、Dart 源码、内置官方插件和回归测试。

## 能做什么

底栏四格: 首页 / 资源商店 / 设置 / 设备。字体页与图标页是干完就走的活, 从首页卡片推入,
占底栏会把常用的四个入口挤掉。

| 页面 | 能力 |
| --- | --- |
| 首页 | 字体制作、图标制作、打开美化包、连接手环、打开／保存工程 |
| 字体制作 | 子集化和预览，导出独立字体 `.chp` 或直接同步 |
| 图标制作 | 按槽位制作静态或动态图标，导出独立图标 `.chp` 或直接同步 |
| 资源商店 | 空白页, 卖什么还没定 |
| 设置 | 外观(跟随系统/浅色/深色)、界面风格(纸片/色场)、导航文字开关、液态玻璃底栏、制作默认值 |
| 设备 | 列已配对设备、主动搜附近设备并就地配对、连 SPP、看能力位与权限、开发者模式 |
| 文件 | 浏览手环目录、下载单个文件或整目录(录像)、上传、新建目录、重命名、删除 |
| 安装资源包 | 直接选一份 `.chp` 安装到手环空闲槽位 |
| 安装插件 | 勾选内置官方插件或导入多份 `.chx`，按队列逐项安装 |
| Core 模块 | P67 实验版支持免重启加载、停用清理、重传启用及模块诊断 |
| NSH 终端 | 全屏终端，解释 ANSI 颜色与擦行，支持 Ctrl+C 和清屏 |

宽屏（≥900 逻辑像素）把底栏换成左侧导航栏，可收起成图标条；设置里能把底栏切成
苹果 iOS 那种液态玻璃，默认仍是原来的纸片底栏。

- [`.chp` 美化包](docs/CHAOS-PACK-V1.md)：一份只能是字体或图标，含目标机型与资源校验信息。
- `.chaosproj`：可继续编辑的工程，格式不变。
- 旧投递表盘 `.bin`：从「打开工程」导入，制作页也保留兼容导出。

美化包可按 10 Pro 或 9 Pro 的资源规格生成。首版直传仅开放给支持 ChaosConnect 资源安装的
10 Pro；9 Pro 仍可走旧投递表盘。资源经手环确认和校验后安装到空闲槽位，不自动切换。

## 插件与阶段计划

连接运行 Chaos 的小米手环 10 Pro（固件 **3.101.043**）后，在「设备 → 官方插件」勾选要安装的项目，也可以从「选择插件包」导入多份 `.chx`。构建 8 的抽屉默认占全屏 60%，可上下拖动横条调节高度。队列逐项显示传输进度及安装结果，断开连接时停止后续投递。

「管理原生插件」支持多选启用、停用和删除。兼容的官方原生插件写入后可以在当前开机中加载，宿主确认就绪时显示成功。若结果尚待确认，可从「插件诊断」查看对应槽位的日志。同步器的「文件 → 下载此目录」通过安卓系统目录选择器保存本地文件。

P0 的四个桌面、美化插件与 P1 的六个工具插件已内置。P2 暂停在字体热替换预览，安装该插件需支持官方目录级别 3 的手环宿主。固件适配、剩余七组功能、恢复顺序和验收条件见 [Chaos 插件阶段计划](https://github.com/WenHuaYiYang/Chaos-Module/blob/codex/plugin-platform/docs/PLUGIN-ROADMAP.md)。同步器侧的测试范围和配套表见[插件使用与验证](docs/PLUGIN-SYNC.md)。

## 通信

重写版 Core 的 P4 模块入口在「设备 → Core 模块」。当前内置文件管理目录预览，配套使用 P67 实验安装包。具体构建及真机验收范围见[插件使用与验证](docs/PLUGIN-SYNC.md#重写版-core-实验投递)。

```
手机 ──经典蓝牙 SPP/RFCOMM── 手环
      UUID 43434e31-0001-4a10-8000-4348414f5301, 通道 19

      u32LE 长度 + WearPacket(protobuf 包裹)
        └─ ChaosConnect 帧: 'CCN1' + 版本 + flags + op + status + req + len + payload + CRC-32
             └─ 16 字节帧头，单块 ≤ 2048 字节，App 按协商窗口每批最多 4 块
```

帧头里的 `req` 不是独立自增的请求号 —— 固件拿它去比外层 WearPacket `packet id` 的低 16 位,
对不上就整帧静默丢弃, 连 HELLO 都不回。所以一次请求只分配一个 id, `req = id & 0xFFFF`
(`lib/protocol/cc_client.dart` 的 `_allocIds`)。

协议细节见 Chaos-Module 仓库的 `docs/CHAOSCONNECT-ANDROID.md`。本仓库的 Dart 实现在
`lib/protocol/`(帧编解码, 有金标准 hex 向量对拍)与 `lib/chaos/`(文件引擎、投递包、NSH)。

**载波是自己写的 MethodChannel**, 不走 `flutter_bluetooth_serial` —— 那个包把 UUID 写死成
SPP 默认值, 连不上手环的私有服务。两端同名同语义(方法 `adapter` / `permissions` /
`bonded` / `discover` / `pair` / `connect` / `send` / `close`, 回调 `chunk` / `closed`):

- Android: `android/app/src/main/kotlin/com/chaos/chaos_bandpack/MainActivity.kt`

握手后，空闲时发 PING 续期，避免手环在 15 秒无有效请求后清掉会话、蓝牙却仍显示已连接。
失联后同步器释放旧串口，可以直接点「重连」，不会重发之前的写入或终端命令。
终端返回 BUSY 则只是手环终端正忙，不会因此关闭文件连接。

`bonded` 只读系统确认已配对的设备，不发无线信号；`discover` 才主动扫描附近设备。
首次配对须在手环上点「发起蓝牙配对」，页面常亮不会延长 60 秒的配对窗口。

## 目录

```
lib/
  protocol/   CRC-32、CCN1 帧、WearPacket protobuf、帧链路、客户端
  chaos/      SPP 载波、会话、文件引擎、投递包、NSH
  pack/       CIPK、容器(10 Pro / 9 Pro)、打包器、预览块
  icon/       LVGL 图标编解码、DGF1、GIF 合成、槽位表
  font/       字符集、sfnt 解析、子集化、度量归一
  make/       把上面几层串起来的用例接口
  project/    .chaosproj 工程容器、投递包反推、动作
  ui/         Paper 主题、动效、页面与外壳(底栏四格 + 推入式制作页)
```

## 构建

准备 Flutter、JDK 21、Android SDK Platform 36、Build Tools 36.0.0 和 NDK 28.2.13676358。

```sh
flutter pub get
flutter test
flutter build apk --debug --target-platform android-arm64
```

依赖已缓存时，可设置 `ANDROID_HOME` 并运行 `bash tool/build_apk.sh debug` 离线构建。可用 `CHAOS_FLUTTER_MAVEN` 指定本地 Flutter 引擎镜像。普通构建使用仓库内资产。更新打包素材时使用 `dart run tool/sync_assets.dart ../Chaos-Module`。

界面按手机的 468x880 设计, 平板/桌面窗口拉到 760 逻辑像素以上时首页自动排两列,
单页内容限宽 720、底栏胶囊限宽 460 并居中。

打基础包要四件素材, 从 Chaos-Module 检出同步进 `assets/pack/`:
`chaos_sup.ko`、`chaos_icon.bin`、`font_pack.lua`、`icon_pack.lua`。
9 Pro 额外一份 `n67_importer.lua.in`。缺了会在打包时报 `MissingPackAsset`。

`chaos_icon.bin` 用 `CHAOS_ICON_SIZE=96 python tools/gen_chaos_icon.py tools/chaos.png out`
现场生成, 别拿仓库里 112px 的旧版。

## 测试

```bash
dart test        # 纯 Dart: 协议/打包/图标/字体/引擎
flutter test     # 依赖 dart:ui 的: 工程动作、UI 冒烟
```

金标准在 `test/fixtures/`, 来自 Kotlin 版 `app/src/test/resources/gif/`。
打包层的对拍是逐字节的: 同一份输入, Dart 出的容器必须和 PC 脚本/Kotlin 版完全相同。
