package com.chaosstudio.sync

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream
import java.io.OutputStream
import java.security.SecureRandom
import java.util.Base64
import java.util.LinkedHashSet
import java.util.UUID
import java.util.concurrent.Executors

/**
 * ChaosConnect 的标准经典蓝牙 SPP 载波。
 *
 * 设备侧(Chaos-Module supervisor/bridge/android_radio.inc)注册的是**私有 UUID**
 * 43434e31-0001-4a10-8000-4348414f5301、服务通道 19、最多 1 条连接;Android 侧按
 * 文档用公开的 createRfcommSocketToServiceRecord(UUID) 连接,由系统完成配对与安全连接,
 * 不反射隐藏的 classic L2CAP API。
 *
 * 这一层只管字节:把 socket 读到的裸流原样抛给 Dart,Dart 侧 FrameLink 负责切
 * “u32LE 长度 + WearPacket”的流帧。所以这里不做任何协议解析,也不解析分片。
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.chaosstudio.sync/spp"
        private const val PERM_CODE = 0x5350
        private const val READ_CHUNK = 4096
    }

    private var channel: MethodChannel? = null
    // Only the main thread publishes a connection or replies to Flutter.
    // Workers retain their own socket, never the next connection's streams.
    private class Link(var opening: MethodChannel.Result?, val miToken: Long = 0) {
        @Volatile var mi: MiWear? = null
        var eligible = false
        var output: OutputStream? = null
        private var socket: BluetoothSocket? = null
        private var cancelled = false

        @Synchronized fun attach(candidate: BluetoothSocket): Boolean {
            if (cancelled) return false
            socket = candidate
            return true
        }

        @Synchronized fun retire(): BluetoothSocket? {
            cancelled = true
            return socket.also { socket = null }
        }
    }
    private var link: Link? = null
    private val io = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPermissions: ((Boolean) -> Unit)? = null
    private var documentExports: DocumentExports? = null

    private val adapter: BluetoothAdapter?
        get() = (getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        documentExports = DocumentExports(this, messenger, io)
        attachMiWear(messenger)
        attachMiAccount(messenger)
        val ch = MethodChannel(messenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "adapter" -> result.success(adapterState())
                "permissions" -> permissions(result, discovery = false) { result.success(it) }
                "bonded" -> result.success(bondedDevices())
                "discover" -> permissions(result, discovery = true) { granted ->
                    if (granted) {
                        discover(call.argument<Int>("timeoutMs") ?: 12000, result)
                    } else {
                        val message = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
                            "请允许同步器查找附近设备" else "搜索附近蓝牙设备需要定位权限"
                        result.error("permission", message, null)
                    }
                }
                "pair" -> pair(call.argument<String>("address").orEmpty(), result)
                "connect" -> connect(
                    call.argument<String>("address").orEmpty(),
                    call.argument<String>("uuid").orEmpty(),
                    result,
                )
                "send" -> send(call.argument<ByteArray>("bytes"), result)
                "close" -> disconnect(result)
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (documentExports?.onActivityResult(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private fun adapterState(): String {
        val a = adapter ?: return "unsupported"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) {
            return "unauthorized"
        }
        return if (a.isEnabled) "on" else "off"
    }

    private fun permissions(result: MethodChannel.Result, discovery: Boolean, done: (Boolean) -> Unit) {
        val needed = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(Manifest.permission.BLUETOOTH_CONNECT)
                if (discovery) add(Manifest.permission.BLUETOOTH_SCAN)
            } else if (discovery) {
                add(Manifest.permission.ACCESS_FINE_LOCATION)
            }
        }.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (needed.isEmpty()) {
            done(true)
            return
        }
        if (pendingPermissions != null) {
            result.error("busy", "已有权限请求在进行", null)
            return
        }
        pendingPermissions = done
        try {
            requestPermissions(needed.toTypedArray(), PERM_CODE)
        } catch (_: RuntimeException) {
            pendingPermissions = null
            done(false)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERM_CODE) return
        val r = pendingPermissions
        pendingPermissions = null
        r?.invoke(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
    }

    private fun bondedDevices(): List<Map<String, String>> {
        if (adapterState() != "on") return emptyList()
        return try {
            adapter?.bondedDevices?.map {
                mapOf("address" to it.address, "name" to (it.name ?: it.address))
            }.orEmpty()
        } catch (e: SecurityException) {
            emptyList()
        }
    }

    private fun Intent.peer(): BluetoothDevice? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }

    private fun listen(receiver: BroadcastReceiver, filter: IntentFilter) {
        // Bluetooth broadcasts may come from a privileged process outside the system UID.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }
    }

    private fun unlisten(receiver: BroadcastReceiver?) {
        if (receiver != null) {
            try { unregisterReceiver(receiver) } catch (_: IllegalArgumentException) {}
        }
    }

    /** 搜索期间挂着的广播接收器与答复。一次只允许搜一轮。 */
    private var scanResult: MethodChannel.Result? = null
    private var scanReceiver: BroadcastReceiver? = null
    private var scanTimeout: Runnable? = null

    private fun discover(timeoutMs: Int, result: MethodChannel.Result) {
        val a = adapter
        if (a == null) { result.error("unsupported", "本机没有蓝牙适配器", null); return }
        if (!a.isEnabled) { result.error("off", "蓝牙未开启", null); return }
        if (scanResult != null || pairResult != null || link != null) { result.error("busy", "蓝牙正忙", null); return }
        scanResult = result

        // 搜到的设备按地址去重: 同一个手环会随着信号强弱被重复上报好几次。
        val found = LinkedHashMap<String, Map<String, Any>>()
        // 先把已配对的塞进去 —— 它们不会出现在 discovery 的广播里, 但界面上要一起显示。
        for (d in bondedDevices()) {
            found[d["address"]!!] = mapOf(
                "address" to d["address"]!!,
                "name" to d["name"]!!,
                "paired" to true,
            )
        }

        val receiver = object : BroadcastReceiver() {
            private var started = false

            override fun onReceive(context: Context?, intent: Intent?) {
                if (scanReceiver !== this) return
                when (intent?.action) {
                    BluetoothAdapter.ACTION_DISCOVERY_STARTED -> started = true
                    BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                        if (started) finishDiscover(found.values.toList())
                    }
                    BluetoothDevice.ACTION_FOUND -> {
                        try {
                            val device = intent.peer() ?: return
                            val address = device.address
                            found[address] = mapOf(
                                "address" to address,
                                "name" to (device.name ?: address),
                                "paired" to (device.bondState == BluetoothDevice.BOND_BONDED),
                            )
                        } catch (_: SecurityException) {
                            finishDiscover(error = "搜索权限已被撤销")
                        }
                    }
                }
            }
        }
        try {
            a.cancelDiscovery()
            listen(receiver, IntentFilter(BluetoothDevice.ACTION_FOUND).apply {
                addAction(BluetoothAdapter.ACTION_DISCOVERY_STARTED)
                addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            })
            scanReceiver = receiver
            val finish = Runnable { finishDiscover(found.values.toList()) }
            scanTimeout = finish
            main.postDelayed(finish, timeoutMs.toLong().coerceIn(1000L, 30000L))
            if (!a.startDiscovery()) finishDiscover(error = "无法开始搜索，请检查系统蓝牙状态")
        } catch (_: SecurityException) {
            finishDiscover(error = "未获准搜索附近设备")
        } catch (_: RuntimeException) {
            finishDiscover(error = "无法启动蓝牙搜索")
        }
    }

    private fun finishDiscover(peers: List<Map<String, Any>> = emptyList(), error: String? = null) {
        val r = scanResult ?: return
        scanResult = null
        scanTimeout?.let { main.removeCallbacks(it) }
        scanTimeout = null
        unlisten(scanReceiver)
        scanReceiver = null
        try { adapter?.cancelDiscovery() } catch (_: SecurityException) {}
        if (error == null) r.success(peers) else r.error("discovery", error, null)
    }

    private var pairReceiver: BroadcastReceiver? = null
    private var pairResult: MethodChannel.Result? = null
    private val pairTimeout = Runnable { finishPair("配对超时，请检查手机和手环上的配对请求") }

    private fun finishPair(error: String? = null) {
        val result = pairResult ?: return
        pairResult = null
        main.removeCallbacks(pairTimeout)
        unlisten(pairReceiver)
        pairReceiver = null
        if (error == null) result.success(true) else result.error("pair", error, null)
    }

    private fun pair(address: String, result: MethodChannel.Result) {
        val a = adapter
        if (a == null) { result.error("unsupported", "本机没有蓝牙适配器", null); return }
        if (!BluetoothAdapter.checkBluetoothAddress(address)) { result.error("argument", "蓝牙地址无效", null); return }
        if (scanResult != null || pairResult != null || link != null) { result.error("busy", "蓝牙正忙", null); return }
        pairResult = result
        try {
            val device = a.getRemoteDevice(address)
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (pairReceiver !== this || intent?.action != BluetoothDevice.ACTION_BOND_STATE_CHANGED) return
                    if (intent.peer()?.address != address) return
                    try {
                        // A broadcast about another device or a stale intermediate
                        // state must never mark this device paired.
                        when (device.bondState) {
                            BluetoothDevice.BOND_BONDED -> finishPair()
                            BluetoothDevice.BOND_NONE -> finishPair("配对未完成，请在手机和手环上确认")
                        }
                    } catch (_: SecurityException) { finishPair("蓝牙配对权限已被撤销") }
                }
            }
            listen(receiver, IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED))
            pairReceiver = receiver
            main.postDelayed(pairTimeout, 60000L)
            when (device.bondState) {
                BluetoothDevice.BOND_BONDED -> finishPair()
                BluetoothDevice.BOND_BONDING -> Unit
                else -> if (!device.createBond()) finishPair("无法发起配对，请检查手环是否可被发现")
            }
        } catch (_: SecurityException) {
            finishPair("没有蓝牙配对权限")
        } catch (_: RuntimeException) {
            finishPair("无法发起蓝牙配对")
        }
    }

    private var miChannel: MethodChannel? = null
    private var miAccountChannel: MethodChannel? = null
    private var miAccountState: String? = null
    private var miAccountRedirect: String? = null
    private var miAccountAccessToken: String? = null

    private fun randomOAuthState(): String {
        val bytes = ByteArray(24)
        SecureRandom().nextBytes(bytes)
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
    }

    private fun parseFragment(uri: Uri): Map<String, String> {
        val fragment = uri.fragment ?: return emptyMap()
        return fragment.split('&').mapNotNull { part ->
            val pieces = part.split('=', limit = 2)
            if (pieces.size != 2) return@mapNotNull null
            val key = Uri.decode(pieces[0])
            val value = Uri.decode(pieces[1])
            if (key.isEmpty()) null else key to value
        }.toMap()
    }

    private fun finishMiAccountCallback(intent: Intent?) {
        val uri = intent?.data ?: return
        val expected = miAccountRedirect ?: return
        if (uri.toString().substringBefore('#') != expected) return
        val expectedState = miAccountState ?: return
        val values = parseFragment(uri)
        miAccountState = null
        miAccountRedirect = null
        if (values["state"] != expectedState) {
            miAccountChannel?.invokeMethod("event", mapOf("status" to "ERROR", "message" to "登录状态校验失败"))
            return
        }
        val error = values["error"]
        if (error != null) {
            miAccountAccessToken = null
            miAccountChannel?.invokeMethod("event", mapOf("status" to "ERROR", "message" to "小米账号授权被拒绝"))
            return
        }
        val token = values["access_token"]
        if (token.isNullOrEmpty()) {
            miAccountChannel?.invokeMethod("event", mapOf("status" to "ERROR", "message" to "小米账号没有返回访问令牌"))
            return
        }
        // Keep the bearer token in process memory only. Public Xiaomi API docs
        // do not document an AuthKey exchange, so this is never called an AuthKey.
        miAccountAccessToken = token
        miAccountChannel?.invokeMethod("event", mapOf("status" to "AUTHORIZED"))
    }

    private fun attachMiAccount(messenger: io.flutter.plugin.common.BinaryMessenger) {
        val api = MethodChannel(messenger, "com.chaosstudio.sync/miaccount")
        miAccountChannel = api
        api.setMethodCallHandler { call, result ->
            when (call.method) {
                "login" -> {
                    val clientId = call.argument<String>("clientId")?.trim().orEmpty()
                    val redirect = call.argument<String>("redirectUri")?.trim().orEmpty()
                    if (clientId.isEmpty() || redirect.isEmpty()) {
                        result.error("config", "未配置 ChaosStudio 小米 OAuth client_id 或回调地址", null)
                        return@setMethodCallHandler
                    }
                    val redirectUri = try { Uri.parse(redirect) } catch (_: Exception) { null }
                    if (redirectUri == null || redirectUri.scheme != "chaosstudio" ||
                        redirectUri.host != "oauth" || redirectUri.path != "/xiaomi") {
                        result.error("config", "小米 OAuth 回调地址必须是 chaosstudio://oauth/xiaomi", null)
                        return@setMethodCallHandler
                    }
                    val state = randomOAuthState()
                    miAccountState = state
                    miAccountRedirect = redirect
                    val authorize = Uri.parse("https://account.xiaomi.com/oauth2/authorize").buildUpon()
                        .appendQueryParameter("client_id", clientId)
                        .appendQueryParameter("redirect_uri", redirect)
                        .appendQueryParameter("response_type", "token")
                        .appendQueryParameter("scope_provider", "healthkit")
                        .appendQueryParameter("state", state)
                        .build()
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, authorize))
                        result.success(null)
                    } catch (_: Exception) {
                        miAccountState = null
                        miAccountRedirect = null
                        result.error("browser", "无法打开小米账号授权页面", null)
                    }
                }
                "status" -> result.success(miAccountAccessToken != null)
                "logout" -> {
                    miAccountAccessToken = null
                    miAccountState = null
                    miAccountRedirect = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun attachMiWear(messenger: io.flutter.plugin.common.BinaryMessenger) {
        val api = MethodChannel(messenger, "com.chaosstudio.sync/miwear")
        miChannel = api
        api.setMethodCallHandler { call, result ->
            val token = call.argument<Long>("token") ?: 0L
            val current = link?.takeIf { token > 0 && it.miToken == token }
            when (call.method) {
                "connect" -> {
                    val key = call.argument<ByteArray>("key")
                    val address = call.argument<String>("address").orEmpty()
                    val radio = adapter
                    val error = when {
                        token <= 0 || key?.size != 16 || !BluetoothAdapter.checkBluetoothAddress(address) ->
                            "请选择手环并填写 32 位十六进制 AuthKey"
                        link != null || scanResult != null || pairResult != null -> "蓝牙正忙"
                        radio == null || adapterState() != "on" -> "请检查蓝牙和连接权限"
                        else -> null
                    }
                    if (error != null || key == null || radio == null) {
                        key?.fill(0)
                        result.error("connect", error ?: "无法连接", null)
                    } else {
                        val pending = Link(null, token)
                        link = pending
                        miTimeout(pending, "未连接到小米服务，请检查配对并断开其他连接", 20000)
                        io.execute { miReadLoop(pending, radio, address, key) }
                        result.success(null)
                    }
                }
                "install" -> {
                    val edition = call.argument<String>("edition")
                    val peer = current?.mi
                    if (current == null || peer == null || !current.eligible ||
                        (edition != "full" && edition != "little")) {
                        result.error("install", "设备或固件不匹配，禁止安装", null)
                    } else {
                        current.eligible = false
                        miTimeout(current, "读取安装器超时", 15000)
                        io.execute {
                            try {
                                val index = assets.open("chaos/index.json").bufferedReader().use {
                                    org.json.JSONObject(it.readText())
                                }
                                require(index.getString("id") == MiInstaller.ID &&
                                    index.getString("ap") == MiInstaller.AP &&
                                    index.getString("target") == MiInstaller.TARGET)
                                val item = index.getJSONObject(edition)
                                val image = assets.open("chaos/chaos-$edition.bin").use { it.readBytes() }
                                require(item.getInt("size") == image.size)
                                peer.install(MiInstaller(edition, image, item.getString("sha256")))
                            } catch (_: Exception) {
                                main.post { endLink(current, "安装器校验或设备复核失败") }
                            }
                        }
                        result.success(null)
                    }
                }
                "close" -> {
                    current?.let { endLink(it, "已取消", manual = true) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun miTimeout(current: Link, reason: String, ms: Long) {
        main.removeCallbacksAndMessages(current)
        main.postAtTime({ endLink(current, reason) }, current, SystemClock.uptimeMillis() + ms)
    }

    private fun miReadLoop(current: Link, radio: BluetoothAdapter, address: String, key: ByteArray) {
        var reason = "小米服务已断开，请检查蓝牙或断开其他同步器"
        try {
            try { radio.cancelDiscovery() } catch (_: SecurityException) {}
            val device = radio.getRemoteDevice(address)
            if (device.bondState != BluetoothDevice.BOND_BONDED || device.address != address) {
                reason = "请先在系统中配对这台手环"
                return
            }
            val candidates = LinkedHashSet<UUID>()
            device.uuids.orEmpty().map { it.uuid }
                .filter { it.toString().startsWith("00001101-", ignoreCase = true) }
                .forEach { candidates.add(it) }
            candidates.add(UUID.fromString("00001101-0000-1000-8000-00805f9b34fb"))
            var socket: BluetoothSocket? = null
            var lastFailure: Exception? = null
            for (service in candidates.take(3)) {
                val candidate = try { device.createRfcommSocketToServiceRecord(service) }
                catch (e: Exception) { lastFailure = e; continue }
                if (!current.attach(candidate)) {
                    closeSocketOnly(candidate)
                    return
                }
                try {
                    candidate.connect()
                    socket = candidate
                    break
                } catch (e: Exception) {
                    lastFailure = e
                    closeSocketOnly(candidate)
                }
                if (link !== current) return
                try { Thread.sleep(180L) } catch (_: InterruptedException) { return }
            }
            if (socket == null) throw lastFailure ?: java.io.IOException("无法打开小米服务串口")
            if (device.bondState != BluetoothDevice.BOND_BONDED || socket.remoteDevice.address != address) return
            val peer = MiWear(socket.outputStream, key) { stage, identity, sent, total ->
                main.post {
                    if (link !== current) return@post
                    val eligible = identity?.eligible() == true
                    current.eligible = stage == "READY" && eligible
                    miChannel?.invokeMethod("event", mapOf(
                        "token" to current.miToken, "stage" to stage,
                        "model" to identity?.model, "product" to identity?.product,
                        "firmware" to identity?.firmware, "eligible" to eligible,
                        "sent" to sent, "total" to total
                    ))
                    when (stage) {
                        "DONE" -> endLink(current, "完成", manual = true)
                        "READY" -> miTimeout(current, "连接已闲置，请重新验证", 180000)
                        "RESULT" -> miTimeout(current, "未收到安装回执，请在手环查看表盘列表", 60000)
                        "SEND" -> miTimeout(current, "传输中断，请重新连接", 20000)
                        else -> miTimeout(current, "手环未回复，请检查固件及连接状态", 25000)
                    }
                }
            }
            current.mi = peer
            peer.use { it.run(socket.inputStream) }
        } catch (e: MiWear.Failure) {
            reason = e.message ?: "手环拒绝了本次操作"
        } catch (e: SecurityException) {
            reason = if (e.message == "AuthKey 与手环不匹配") "AuthKey 与手环不匹配" else "请检查蓝牙权限"
        } catch (e: java.io.IOException) {
            if (e.message?.startsWith("手环拒绝安装") == true) reason = e.message!!
        } catch (_: Exception) {
            reason = "无法完成小米服务验证"
        } finally {
            key.fill(0)
            main.post { endLink(current, reason) }
        }
    }

    private fun connect(address: String, uuid: String, result: MethodChannel.Result) {
        if (!BluetoothAdapter.checkBluetoothAddress(address) || uuid.isEmpty()) {
            result.error("argument", "蓝牙地址或服务标识无效", null)
            return
        }
        if (link != null || scanResult != null || pairResult != null) {
            result.error("busy", "蓝牙正忙", null)
            return
        }
        val a = adapter
        if (a == null) { result.error("unsupported", "本机没有蓝牙适配器", null); return }
        if (adapterState() != "on") { result.error("off", "请检查蓝牙开关和连接权限", null); return }
        val current = Link(result)
        link = current
        main.postAtTime({
            if (link === current && current.opening != null) {
                endLink(current, "连接超时，请打开手环的 ChaosConnect 后重试")
            }
        }, current, SystemClock.uptimeMillis() + 20000L)
        io.execute {
            try {
                // Connecting an already paired watch does not require scan permission.
                try { a.cancelDiscovery() } catch (_: SecurityException) {}
                val socket = a.getRemoteDevice(address)
                    .createRfcommSocketToServiceRecord(UUID.fromString(uuid))
                if (!current.attach(socket)) {
                    closeSocketOnly(socket)
                    return@execute
                }
                socket.connect()
                val input = socket.inputStream
                val output = socket.outputStream
                main.post {
                    if (link === current) {
                        main.removeCallbacksAndMessages(current)
                        current.output = output
                        val opening = current.opening
                        current.opening = null
                        opening?.success(null)
                    }
                }
                readLoop(current, input)
            } catch (e: Exception) {
                main.post {
                    val reason = when {
                        e is SecurityException -> "没有蓝牙连接权限"
                        current.opening != null -> "未能打开蓝牙串口，请确认手环已配对并开启 ChaosConnect"
                        else -> "蓝牙连接已中断"
                    }
                    endLink(current, reason)
                }
            }
        }
    }

    private fun readLoop(current: Link, input: InputStream) {
        val buf = ByteArray(READ_CHUNK)
        while (true) {
            val n = input.read(buf)
            if (n <= 0) break
            val data = buf.copyOf(n)
            main.post { if (link === current) channel?.invokeMethod("chunk", data) }
        }
        main.post { endLink(current, "手环已关闭连接") }
    }

    private fun send(bytes: ByteArray?, result: MethodChannel.Result) {
        if (bytes == null || bytes.isEmpty()) { result.success(null); return }
        val current = link
        val target = current?.output
        if (target == null) { result.error("closed", "蓝牙未连接", null); return }
        io.execute {
            try {
                target.write(bytes)
                target.flush()
                main.post {
                    if (link === current) result.success(null)
                    else result.error("closed", "蓝牙连接已结束", null)
                }
            } catch (_: Exception) {
                main.post {
                    result.error("write", "蓝牙发送失败，请重新连接", null)
                    endLink(current, "蓝牙发送失败，请重新连接")
                }
            }
        }
    }

    private fun closeSocketOnly(s: BluetoothSocket) {
        try { s.close() } catch (_: Exception) {}
    }

    // Called on the main thread. Reject late chunks, EOF and failed writes
    // before interrupting the blocking connect/read on its own socket.
    private fun endLink(current: Link, reason: String, manual: Boolean = false) {
        if (link !== current) return
        link = null
        main.removeCallbacksAndMessages(current)
        current.retire()?.let { closeSocketOnly(it) }
        if (current.miToken != 0L) {
            if (!manual) miChannel?.invokeMethod("event", mapOf(
                "token" to current.miToken, "stage" to "ERROR", "error" to reason
            ))
            return
        }
        val pending = current.opening
        current.opening = null
        current.output = null
        if (pending != null) pending.error(if (manual) "canceled" else "connect", reason, null)
        else if (!manual) channel?.invokeMethod("closed", reason)
    }

    private fun disconnect(result: MethodChannel.Result) {
        link?.takeIf { it.miToken == 0L }?.let { endLink(it, "已取消连接", manual = true) }
        result.success(null)
    }

    override fun onDestroy() {
        pendingPermissions?.invoke(false)
        pendingPermissions = null
        finishDiscover(error = "搜索已取消")
        finishPair("配对已取消")
        link?.let { endLink(it, "已取消连接", manual = true) }
        documentExports?.close()
        documentExports = null
        io.shutdownNow()
        miChannel?.setMethodCallHandler(null)
        miChannel = null
        miAccountChannel?.setMethodCallHandler(null)
        miAccountChannel = null
        miAccountAccessToken = null
        channel?.setMethodCallHandler(null)
        channel = null
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        finishMiAccountCallback(intent)
    }
}
