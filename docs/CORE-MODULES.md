# Core 模块使用与验证

手环侧使用支持 Cube 的 Core 及授权的 ChaosConnect 文件通道。模块目录支持小米手环 10 Pro `3.101.043` 和小米手环 9 Pro `3.1.190`，两款设备使用各自的构建产物。

此次手环包提供 Cube 接收和生命周期，设备侧 ChaosConnect 蓝牙服务仍待接入。模拟测试通过固件文件通道和 Android CCN1 回环分别核对两端。

## 安卓同步器

- 连接手环并授权文件读取、写入和重命名。在「设备 → 管理模块」查看手环批准的模块。
- P67 Release 测试包附带官方文件管理 0.4.0 和资源监测 0.2.0。文件管理提供目录浏览和文本、HEX 预览，资源监测为 Chaos 首页提供 CPU、内存与存储读数。同步器根据手环批准的目标、AP 和整包 SHA-256 选取随包模块。
- 抽屉默认占屏幕 60%，可拖顶部横条。勾选后按队列启用或停用，传输和校验分别显示进度。断连会停止后续队列，重连后重新查询实际状态。
- 停用成功会清除可重传的部署文件，保留用户数据。遇到清理未完成可重试停用。再次启用会从手机重新传送。已驻留的同一版本由 Core 安全地重新激活。
- 原生 Cube 目录可一次刷新全部状态。同步器核对手环回传的请求编号后再显示启停结果。可手动读取和展开模块诊断。
- 换手机或清除 App 数据后，抽屉仍会列出手环上正在运行或待清理的模块。可以读取诊断并将它们加入停用队列。重新启用时需要手机上有手环批准的对应模块包。
- 已停用的导入模块可在抽屉里移除。同步器再次确认手环部署文件已清理后，才移除手机保存的包。

## 导入 Cube 模块

Cube 工具生成原生 `.cube`。维护者审查来源与代码后，用 `--approve-cube` 将包登记到对应 Core 构建。App 核对当前手环公布的目标和整包 SHA-256，将导入通过的包存入手机私有模块库。N67 使用 Core 输出目录中含 N67 重定位数据的归档。

```sh
# Cube 仓库，P67 官方文件管理示例
python tools/build.py --firmware /path/to/vela_ap.bin --plugin ../Chaos-Module-FileManagement/cube

# Chaos-Module-Core 仓库
python build.py --target p67-3.101.043 --approve-cube ../Cube/dist/band10pro-3.101.043/plugins/file_management.cube --approve-cube build/p67-3.101.043/resource-cube/resource_monitor.cube

# Android 仓库，构建随 APK 提供的官方模块
python tool/bundle_core_modules.py ../Chaos-Module-Core --target p67-3.101.043 --module file_management --module resource_monitor
flutter build apk --release
```

安装与启动实验 Core 后，在抽屉上方点「导入模块包」，可同时选择多份文件。更新第三方模块须重新批准对应 SHA-256，再生成配套 Core。第三方包由用户导入，APK 只打包官方模块。

### P67 官方文件管理的测试包来源

文件管理业务源码为 Apache-2.0。当前测试包使用下列精确源码和 Cube 构建工具，源码树包含对应许可证、工具链依赖和构建脚本。[文件管理 a6510c9](https://github.com/Chaos-Module/Chaos-Module-FileManagement/tree/a6510c9211611b325a2d9a1aa63671efd3778343) · [Cube b8dfe52](https://github.com/Chaos-Module/Cube/tree/b8dfe5245e5c341c900e280e51daf6eeda08e9e1) · [Cube 构建说明](https://github.com/Chaos-Module/Cube/blob/b8dfe5245e5c341c900e280e51daf6eeda08e9e1/docs/BUILD.md)

P67 文件管理 0.4.0 的测试包 SHA-256 为 `058d2005fa5d53b20fa418ae3a3dbe61cf40c321f3512c53877f897f6b1e0f52`。资源监测 0.2.0 在 Core 使用 Rust Cube 构建工具独立构建。打包工具复制显式指定的官方包，并以对应 Core 构建报告核对字节数和摘要。[资源监测构建说明](https://github.com/Chaos-Module/Chaos-Module-ResourceMonitor/blob/346a0a0/README.md)

旧迁移验证版 Core 的 `--p2-probe` 仍可用原测试包复现。

## 手环验收

1. 连接合适的设备，在抽屉勾选两项并启用。确认进度、加载结果、手环业务入口和成功反馈。
2. 停用其中一项。通过文件管理确认部署文件删除，用户设置和文件仍在。重新启用时确认有新的传输进度，加载无需重启。
3. 传输中断开蓝牙。连接恢复后刷新状态，确认未自动重放操作，剩余队列停止。尝试损坏包和手环未批准的包。
4. 在安卓文件管理器下载包含中文名称的大文件，导出含嵌套空目录的文件夹。检查文件内容、目录层级和失败后已导出文件的保留情况。用同一个文件分别记录上传和下载的耗时、字节数与设备版本。

```sh
flutter test
```

主机验证包括 Flutter 小部件、原生包导入和 CCN1 投递回环。P67 Mirage 已验证带编号的查询、启停、部署清理、设置保留及重新投递，使用固件文件通道提交。N67 已通过 ARM 宿主测试。端到端蓝牙、实际吞吐量和手环显示由真机验收。
