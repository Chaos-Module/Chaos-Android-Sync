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
