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
| 字体制作 | 支持精简、含繁体和不精简。不精简保留原字体全部字形与排版数据，导出独立字体 `.chp` 或直接同步 |
| 图标制作 | 按槽位制作静态或动态图标，导出独立图标 `.chp` 或直接同步 |
| 资源商店 | 空白页, 卖什么还没定 |
| 设置 | 外观(跟随系统/浅色/深色)、界面风格（简洁／纸片／街机）、导航文字开关、制作默认值 |
| 设备 | 列已配对设备、主动搜附近设备并就地配对、连 SPP、看能力位与权限、开发者模式 |
| 文件 | 浏览手环目录、下载单个文件或整目录(录像)、上传、新建目录、重命名、删除 |
| 安装资源包 | 直接选一份 `.chp` 安装到手环空闲槽位 |
| Core 模块 | 管理内置官方模块和已获手环批准的 Cube 模块，支持搜索、批量安装、从手环移除和模块诊断 |
| NSH 终端 | 全屏终端，解释 ANSI 颜色与擦行，支持 Ctrl+C 和清屏 |

新安装默认使用「简洁」。旧版主题会迁入简洁风格，纸片偏好会保留。简洁风格使用暖白底色、实色分组与黑白主按钮，字体和图标制作以两种点色区分。三种风格共用实色导航栏。手机默认使用悬浮底栏，可在「设置」切换为固定底栏。宽屏（≥900 逻辑像素）使用可折叠的左侧导航。

「街机」首页使用手绘的轨道街区海报，连接状态、主操作和制作入口叠在画面上。海报在底部逐渐融入应用底色，导航和分段切换使用斜切的荧光黄选中态，分段外框、开关与状态框也使用切角。浅色和深色应用同一套交互。构思参考用户提供的五张游戏截图与《绝区零》创作谈。[HoYoLAB 创作谈](https://www.hoyolab.com/article/27972591)

「导航显示文字」随底栏高度平滑切换。四个主页面保留滚动位置。切页有短距离滑动和淡入，制作入口有按压反馈，模块抽屉默认占屏幕高度的 60%，可以拖动顶部横条。简洁风格下松手后会吸附至相邻高度。Android 的减少动画设置会关闭这些位移效果。兼容性、权限、进度和诊断信息仍可在对应操作中查看。

- [`.chp` 美化包](docs/CHAOS-PACK-V1.md)：一份只能是字体或图标，含目标机型与资源校验信息。
- `.chaosproj`：可继续编辑的工程，格式不变。
- 旧投递表盘 `.bin`：从「打开工程」导入，制作页也保留兼容导出。

美化包可按 10 Pro 或 9 Pro 的资源规格生成。首版直传仅开放给支持 ChaosConnect 资源安装的
10 Pro；9 Pro 仍可走旧投递表盘。资源经手环确认和校验后安装到空闲槽位，不自动切换。

## 首次连接 Chaos 2.0

本次配套为小米手环 10 Pro 3.101.043 与同步器 2.0.0+24。在手环上打开 Chaos，点首页右上角「⋯」进入「更多」，选择「ChaosConnect → 启用」，等待显示「等待手机连接」。已完成经典蓝牙配对的手机可以直接在同步器「设备」页点选手环。首次配对时，在手环点「允许发现 60 秒」，再用手机搜索并按系统提示配对。保持手环的 Connect 页面可见，连接后在手环选择本次权限。配对和访问授权分别确认。

| 手环选择 | 手机可用操作 |
| --- | --- |
| 仅查看模块状态 | 查看目录、模块状态和连接测速 |
| 模块管理 | 查看、投递、启用和移除获 Core 批准的 Cube |
| 下载截图与录屏 | 查看状态，浏览、导出已完成的截图与录像 |
| 拒绝连接 | 无文件和模块访问权限 |

如需切换权限，点「重新连接并更改权限」。手环须再次确认，60 秒内未确认即过期。断线后可重连，未完成的写入不会自动重发。测速验证每个回显数据块，显示载荷双向合计吞吐量。

设备页还提供「安装 Chaos」入口。它通过已配对的经典蓝牙小米服务和本地 AuthKey 完成认证，读取手环返回的型号、产品标识和精确固件版本，只有匹配 P67 3.101.043 才开放 Little 或 Full 安装。AuthKey 仅在本次连接内使用，连接结束即清除。同步器不会读取其他应用的账号会话。

设备页的「小米账号」入口使用小米公开 OAuth 隐式授权。正式启用前，ChaosStudio 需要在小米开发者平台登记应用和 `chaosstudio://oauth/xiaomi` 回调地址，然后用 `--dart-define=XIAOMI_CLIENT_ID=...` 构建。应用只在进程内保留访问令牌，并用 `state` 校验回调，不在应用内收集账号密码。小米公开接口没有定义从访问令牌换取手环 AuthKey 的接口，所以账号授权不会自动生成 AuthKey，仍需用户提供与已绑定设备对应的 AuthKey。具体边界见 [小米账号与 AuthKey](docs/XIAOMI-AUTH.md)。

此版 Core 的文件页只读，仅列出 `/data/chaos/media` 和 `/data/offlinelog` 下符合命名和文件头要求的媒体。旧固件端的任意路径读写、NSH、开发者模式和美化资源直传各自需要设备提供相应能力。新 Core 不宣告这些能力。

## 模块管理与文件导出

连接小米手环 10 Pro（固件 **3.101.043**），在「设备 → 管理模块」多选内置官方模块，或从抽屉顶部导入已获当前 Core 批准的 Cube 模块包。队列逐项投递，显示传输及手环校验结果。在「可安装」中点安装或恢复。移除需确认，手环清理归档、运行映像和已部署资源后才算成功，设置和业务数据保留。Little 仅带 Core，按需从手机传输。Full 优先使用经校验的表盘副本，原表盘资源仍占空间。抽屉默认为屏幕的 60%，可用顶部横条调整。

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

- Android: `android/app/src/main/kotlin/com/chaosstudio/sync/MainActivity.kt`

握手后，空闲时发 PING 续期，避免手环在 15 秒无有效请求后清掉会话、蓝牙却仍显示已连接。
失联后同步器释放旧串口，可以直接点「重连」，不会重发之前的写入或终端命令。
终端返回 BUSY 则只是手环终端正忙，不会因此关闭文件连接。

`bonded` 只读系统确认已配对的设备，不发无线信号；`discover` 才主动扫描附近设备。
旧版手环入口为「发起蓝牙配对」，新版为「允许发现 60 秒」。页面常亮不会延长配对窗口。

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

成对发布前，在 Core 仓运行 `python build.py --target p67-3.101.043 --release` 并执行 `python tests/verify_release.py p67-3.101.043`。在此仓运行以下命令，核对两套安装器审批清单、打包签名 Release 并逐个比对 APK 内的 Cube 字节。单独复核现成 APK 时，将 `--build-apk` 换成 `--verify-apk <文件路径>`。

```sh
python tool/bundle_core_modules.py ../Chaos-Module-Core --target p67-3.101.043 --release --build-apk
```

版本号变更后，先运行 `flutter build apk --config-only --release --target-platform android-arm64` 同步 Android 构建配置。依赖已缓存时，可设置 `ANDROID_HOME` 并运行 `bash tool/build_apk.sh` 离线构建 Release 版。需要调试时可显式传入 `debug`。可用 `CHAOS_FLUTTER_MAVEN` 指定本地 Flutter 引擎镜像。普通构建使用仓库内资产。更新打包素材时使用 `dart run tool/sync_assets.dart ../Chaos-Module`。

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


### 街机主题素材

首页及侧栏用 `assets/brand/chaos.svg` 渲染原始 Chaos 标志，包括原画布与底板。

标题和界面正文使用得意黑 Smiley Sans，字库之外的字符回退到 MiSans。字库使用上游发行的 v2.0.1 OTF，随 APK 附带 SIL Open Font License 1.1 原文。[上游发行页](https://github.com/atelier-anchor/smiley-sans/releases/tag/v2.0.1)

首页手绘海报由内置 imagegen 生成。应用使用 `assets/arcade/hand-painted-quarter.webp`。

<details>
<summary>海报生成提示词</summary>

```text
Use case: stylized-concept
Asset type: original hand-painted city poster as the edge-to-edge backdrop of an Android app, portrait design.
Paint a quiet record-shop corner beneath an urban railway in blue hour. It should look hand drawn: flat gouache with visible broad brush edges, restrained colored-pencil or ink seams, understated paper tooth, and lively human imperfections. Arrange three large graphic masses: dark ink-blue sky occupying the top quarter, a diagonal burnt-orange railway viaduct along the far right, and one simple illuminated warm ivory shopfront near the middle right. Two or three broad blue-green reflections on the street. One cobalt accent and one warm tangerine accent only. Eliminate shop signage, wires, newspaper racks, bright clutter, fine brickwork, neon clutter, and rain speckles. Make the left half substantially quieter and dark to hold live typography, with enough architectural shapes near the base for an uninterrupted gradient into the app. Cropped cinema composition and stylized angular perspective of a city-culture poster, not realistic photography or rendered 3-D. No text, letters, logos, interface, people, characters, displays, watch, fitness band, or product. Portrait aspect ratio 2:3.
```

</details>

