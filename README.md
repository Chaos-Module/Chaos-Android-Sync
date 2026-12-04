# Chaos Android 同步器

在 Android 上制作字体和图标，保存为 Chaos 专属美化包（`.chp`），
或经 **ChaosConnect v1** 的经典蓝牙直接同步到手环，不必再生成投递表盘。

本仓库从 [chaos-bandpack](https://github.com/WenHuaYiYang/chaos-bandpack) 的 Flutter 同步器迁入，包含 Android 工程、Dart 源码、内置官方模块和回归测试。

## 能做什么

底栏四格: 首页 / 资源商店 / 设置 / 设备。字体页与图标页是干完就走的活, 从首页卡片推入,
占底栏会把常用的四个入口挤掉。

| 页面 | 能力 |
| --- | --- |
| 首页 | 字体制作、图标制作、打开美化包、连接手环、打开／保存工程 |
| 字体制作 | 子集化和预览，导出独立字体 `.chp` 或直接同步 |
| 图标制作 | 按槽位制作静态或动态图标，导出独立图标 `.chp` 或直接同步 |
| 资源商店 | 空白页, 卖什么还没定 |
| 设置 | 外观(跟随系统/浅色/深色)、界面风格(纸片/Apple 风格)、导航文字开关、液态玻璃底栏、制作默认值 |
| 设备 | 列已配对设备、主动搜附近设备并就地配对、连 SPP、看能力位与权限、开发者模式 |
| 文件 | 浏览手环目录、下载单个文件或整目录(录像)、上传、新建目录、重命名、删除 |
| 安装资源包 | 直接选一份 `.chp` 安装到手环空闲槽位 |
| Core 模块 | 管理内置官方模块和已获手环批准的 Cube 模块，支持批量启停和模块诊断 |
| NSH 终端 | 全屏终端，解释 ANSI 颜色与擦行，支持 Ctrl+C 和清屏 |

宽屏（≥900 逻辑像素）把底栏换成左侧导航栏，可收起成图标条。新安装默认使用「Apple 风格」，原「色场」设置自动迁入。首页、商店、设置、设备和各制作工具使用统一的分组、按钮和横向转场，内页可从边缘滑动返回。文件管理长按项目可打开底部操作菜单，删除和移除模块包有独立确认提示。系统关闭动画时，切页和弹层会直接切换，高对比度模式会使用不透明的导航层。实现参考 [Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/) 的材质、导航和动效规范。

Apple 风格默认开启液态玻璃底栏。按下时透镜抬起，横拖时弹性跟随，经过页签时图标逐渐放大和着色，松手后吸附至目标页签。四个主页面切换时轻微平移并淡入淡出，各页保留自己的滚动位置。工具栏、文件操作和模块面板共用玻璃材质，可在设置中调整透光和模糊程度。效果参考 [FlClash 的浮动底栏](https://github.com/chen08209/FlClash)、[Apple 标签栏指南](https://developer.apple.com/design/human-interface-guidelines/tab-bars) 和 [WWDC26 的界面演示](https://developer.apple.com/videos/play/wwdc2026/269/?time=132)。

内容分组使用连续曲线，分段选择和操作按钮使用胶囊形。返回按钮与正文使用 20 dp 的起始边距。内页大标题沿正文边缘展开，滚动时缩为工具栏标题。玻璃表面默认使用较不透明的色调，滚入工具栏的内容逐步模糊。形状规则参考 [Apple 的 Liquid Glass 迁移指南](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass) 和 [同心圆角文档](https://developer.apple.com/documentation/swiftui/concentricrectangle)，半径按 Android 布局适配。

纸片风格使用 MiSans 和统一的文字层级。首页主标题 34 sp，内页标题 28 sp，列表标题 17 sp，辅助说明 13 sp。分段控件随系统字号换行增高。Apple 风格的底栏、文件操作和关闭按钮使用 Flutter 的 Cupertino 图标，纸片风格的常用图标使用 MingCute。字级参考 [Apple 排版指南](https://developer.apple.com/design/human-interface-guidelines/typography)。

- [`.chp` 美化包](docs/CHAOS-PACK-V1.md)：一份只能是字体或图标，含目标机型与资源校验信息。
- `.chaosproj`：可继续编辑的工程，格式不变。
- 旧投递表盘 `.bin`：从「打开工程」导入，制作页也保留兼容导出。

美化包可按 10 Pro 或 9 Pro 的资源规格生成。首版直传仅开放给支持 ChaosConnect 资源安装的
10 Pro；9 Pro 仍可走旧投递表盘。资源经手环确认和校验后安装到空闲槽位，不自动切换。

## 模块管理与文件导出

连接小米手环 10 Pro（固件 **3.101.043**），在「设备 → 管理模块」多选内置官方模块，或从抽屉顶部导入已获当前 Core 批准的 Cube 模块包。队列逐项投递，显示传输及手环校验结果。停用已确认的模块会清除部署文件，再次启用时从手机重新传送。抽屉默认为屏幕的 60%，可用顶部横条调整。

文件管理器的「下载此目录」使用 Android 系统目录选择器，支持含中文名称的多层目录。首发模块、实验手环包和联调步骤见 [Core 模块使用与验证](docs/CORE-MODULES.md)。

## 通信

```
手机 ──经典蓝牙 SPP/RFCOMM── 手环
      UUID 43434e31-0001-4a10-8000-4348414f5301, 通道 19

      u32LE 长度 + WearPacket(protobuf 包裹)
        └─ ChaosConnect 帧: 'CCN1' + 版本 + flags + op + status + req + len + payload + CRC-32
             └─ 16 字节帧头，单块 ≤ 2048 字节，App 按协商窗口最多保持 4 块在途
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
flutter build apk --release --target-platform android-arm64
```

安卓应用 ID 为 `com.chaosstudio.sync`。Release 默认构建 ARM64 APK，产物位于 `build/app/outputs/flutter-apk/app-release.apk`，发布证书主体为 `CN=WenHuaYiYang, OU=Android, O=ChaosStudio`。

Release 构建从用户目录 `~/.chaosstudio/android-sync/key.properties` 读取签名配置。也可通过环境变量 `CHAOS_ANDROID_SIGNING_PROPERTIES` 指定该文件。文件包含 `storeFile`、`storePassword`、`keyAlias` 和 `keyPassword`，其中 `storeFile` 指向 PKCS#12 密钥库，相对路径以配置文件所在目录为准。签名文件和密码均应保存在仓库外，后续更新继续使用同一应用 ID 和签名密钥。

系统会将新应用 ID 安装为独立应用。旧版下载到共享目录的文件可继续访问，旧版的应用内设置和导入模块需要重新配置或导入。

依赖已缓存时，可设置 `ANDROID_HOME` 并运行 `bash tool/build_apk.sh` 离线构建 Release 版。需要调试时可显式传入 `debug`。可用 `CHAOS_FLUTTER_MAVEN` 指定本地 Flutter 引擎镜像。普通构建使用仓库内资产。更新打包素材时使用 `dart run tool/sync_assets.dart ../Chaos-Module`。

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
