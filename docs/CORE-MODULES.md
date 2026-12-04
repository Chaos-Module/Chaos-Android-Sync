# Core 模块使用与验证

当前目标为小米手环 10 Pro（P67），固件 3.101.043。手环侧使用新版 Core 的实验安装包和可用的 ChaosConnect 文件通道。

## 安卓同步器

- 连接手环并授权文件读取、写入和重命名。在「设备 → 管理模块」查看手环批准的模块。
- 官方模块随 APK 附带。目前可用的是文件管理目录预览。业务模块由各自仓库构建，Core 自动收录已登记、使用当前 ABI 且支持目标固件的官方子模块。
- 抽屉默认占屏幕 60%，可拖顶部横条。勾选后按队列启用或停用，传输和校验分别显示进度。断连会停止后续队列，重连后重新查询实际状态。
- 停用成功会清除可重传的部署文件，保留用户数据。遇到清理未完成可重试停用。再次启用会从手机重新传送。已驻留的同一版本由 Core 安全地重新激活。
- 模块目录协议 2 可以一次刷新全部状态。只在收到对应确认后显示成功。可手动读取和展开模块诊断。
- 已停用的导入模块可在抽屉里移除。同步器再次确认手环部署文件已清理后，才移除手机保存的包。

## 导入 Cube 模块

Cube 为 Chaos 目标生成 `.chaos-module`。Core 构建者应先审查来源与代码，再将包加入目标固件的批准目录。App 比对当前手环公布的目标和 SHA-256，导入通过的包存入手机私有模块库。

```sh
# Cube 仓库
python tools/new_plugin.py cube_sample --host chaos --name "Cube Sample" --output ./build/cube_sample
python tools/chaos_authoring.py ./build/cube_sample --core ../Chaos-Module-Core --output ./build/chaos-arm

# Chaos-Module-Core 仓库
python build.py --target p67-3.101.043 --p2-probe --approve-module ../Cube/build/chaos-arm/cube_sample.chaos-module

# Android 仓库，仅在更新内置官方模块时运行
python tool/bundle_core_modules.py ../Chaos-Module-Core
```

安装与启动实验 Core 后，在抽屉上方点「导入模块包」，可同时选择多份文件。更新第三方模块须重新批准对应 SHA-256，再生成配套 Core。第三方包由用户导入，APK 只打包官方模块。

## 手环验收

1. 连接合适的设备，在抽屉勾选两项并启用。确认进度、加载结果、手环业务入口和成功反馈。
2. 停用其中一项。通过文件管理确认部署文件删除，用户设置和文件仍在。重新启用时确认有新的传输进度，加载无需重启。
3. 传输中断开蓝牙。连接恢复后刷新状态，确认未自动重放操作，剩余队列停止。尝试损坏包和手环未批准的包。
4. 在安卓文件管理器下载包含中文名称的大文件，导出含嵌套空目录的文件夹。检查文件内容、目录层级和失败后已导出文件的保留情况。用同一个文件分别记录上传和下载的耗时、字节数与设备版本。

```sh
flutter test
```

主机验证包括 Flutter 小部件、CCN1 回环、P67 ARM 原厂加载器模拟。实际蓝牙吞吐量、不同文档提供方及手环显示需单独实测。
