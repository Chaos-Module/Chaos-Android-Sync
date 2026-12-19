# 小米账号登录与 AuthKey 边界

同步器现在预留了官方小米 OAuth 隐式授权入口。它打开系统浏览器到小米授权页，使用随机 `state`，返回到 `chaosstudio://oauth/xiaomi` 后由原生层校验回调。访问令牌只保存在当前 Android Activity 的内存里，退出进程即清除，不读取 Mi Fitness 或其他应用的 Cookie、密码、数据库和会话文件。

## 启用条件

ChaosStudio 需要先在小米开发者平台登记应用、健康服务权限和回调地址。构建时传入：

```sh
flutter build apk --release \
  --dart-define=XIAOMI_CLIENT_ID=your-registered-client-id \
  --dart-define=XIAOMI_REDIRECT_URI=chaosstudio://oauth/xiaomi
```

没有 `XIAOMI_CLIENT_ID` 时，界面会保留说明，点击登录会提示尚未配置应用 ID。仓库不包含 client ID、App Secret、账号密码或任何令牌。

## AuthKey 说明

小米公开 [OAuth 总览](https://dev.mi.com/docs/passport/oauth2/)、[授权码说明](https://dev.mi.com/docs/passport/authorization-code/) 和 [健康服务接口说明](https://dev.mi.com/xiaomihyperos/documentation/detail?pId=2333) 说明了授权码、无服务器客户端的隐式授权，以及经过授权的账号/设备数据。公开文档没有定义把 OAuth 访问令牌换成穿戴设备蓝牙 AuthKey 的 API。同步器因此不会把 OAuth 访问令牌冒充 AuthKey，也不会复制 AstroBox 的账号密码登录或读取其他应用会话的做法。

当前安装流程仍按设备绑定的 16 字节 AuthKey 完成 MiWear 挑战认证。认证派生使用 MiWear 的 HMAC-SHA256 会话 KDF，认证完成后只保留会话密钥，AuthKey 在连接线程结束时清零。

如果将来小米为 ChaosStudio 提供正式的 AuthKey 交换权限，应先记录接口版本、授权范围、返回字段和失败行为，再单独实现交换层和回归测试。未取得这些资料前，不能标记“账号登录自动获取 AuthKey”完成。

## 当前开发者平台注册状态

登录后，管理中心可能先显示“成为小米澎湃OS开发者”。当前页面列出的开发者注册流程包括协议签署、基础信息填写和人工审核，并可能要求企业资料及身份材料。ChaosStudio 不会代用户接受协议、填写身份证件或提交审核。完成注册后，仍需在应用服务中创建客户端并申请实际需要的健康服务权限。

如果只是测试安装器，未配置 `XIAOMI_CLIENT_ID` 时仍可使用设备绑定 AuthKey 连接。为了避免手动输入 32 位密钥，安装页提供“从已导出的设备日志导入”，只读取用户主动选择的 `.log`、`.txt` 或 `.json` 文件中的显式 `authKey`、`encrypt_key` 等标签字段，不扫描其他应用私有目录，也不接受无标签的随机 32 位字符串。
