package org.flozvpn.flozvpn_app

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.Display
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ServerSocket
import java.net.Socket
import java.net.URL
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private val channelName = "org.flozvpn/native_status"
    private val reqVpnPermission = 2041
    private var statusChannel: MethodChannel? = null
    private var pendingVpnStart: Map<String, Any?>? = null
    private val urlTestBusy = AtomicBoolean(false)

    private val vpnStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == FlozVpnService.ACTION_STATE_BROADCAST) {
                val state = intent.getStringExtra("state") ?: "disconnected"
                val error = intent.getStringExtra("error")
                statusChannel?.invokeMethod(
                    "onVpnStateChanged",
                    mapOf(
                        "state" to state,
                        "error" to error,
                        "startedAtMs" to intent.getLongExtra("startedAtMs", 0L),
                        "country" to intent.getStringExtra("country").orEmpty(),
                        "nodeName" to intent.getStringExtra("nodeName").orEmpty(),
                        "nodeId" to intent.getStringExtra("nodeId").orEmpty(),
                    ),
                )
            }
        }
    }

    private var pendingDeepLink: String? = null
    private var deepLinkReady = false

    private fun receiveDeepLink(source: Intent) {
        if (source.action != Intent.ACTION_VIEW ||
            !source.scheme.equals("nori", ignoreCase = true) ||
            source.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val link = source.dataString ?: return
        if (deepLinkReady) {
            statusChannel?.invokeMethod("onDeepLink", link)
        } else {
            pendingDeepLink = link
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) receiveDeepLink(intent)
        requestOptimalRefreshRate()
        // Pre-create high-importance push channel so background FCM alerts display immediately on Android 8-16.
        AnnouncementJobService.ensureChannel(this)
        AnnouncementJobService.schedule(this)
        FlozFirebaseMessagingService.syncTopicSubscription(this, AnnouncementJobService.isEnabled(this), force = true)
    }

    override fun onResume() {
        super.onResume()
        requestOptimalRefreshRate()
        FlozFirebaseMessagingService.syncTopicSubscription(this, AnnouncementJobService.isEnabled(this))
        // Immediately push live VPN state when resuming from background or notification
        statusChannel?.invokeMethod("onVpnStateChanged", FlozVpnService.snapshotMap())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveDeepLink(intent)
        statusChannel?.invokeMethod("onVpnStateChanged", FlozVpnService.snapshotMap())
    }

    /**
     * Requests the highest native display refresh rate (e.g. 120 Hz on iQOO Z10 / OriginOS)
     * when battery saver is OFF, preventing OEM 60 Hz caps on sideloaded apps.
     */
    private fun requestOptimalRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            val powerSave = pm?.isPowerSaveMode == true
            val attrs = window.attributes
            if (powerSave) {
                if (attrs.preferredDisplayModeId != 0) {
                    attrs.preferredDisplayModeId = 0
                    window.attributes = attrs
                }
                return
            }
            val disp: Display? = if (Build.VERSION.SDK_INT >= 30) display else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            if (disp == null) return
            val cur = disp.mode
            val best = disp.supportedModes
                .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                .maxByOrNull { it.refreshRate }
            if (best != null && attrs.preferredDisplayModeId != best.modeId) {
                attrs.preferredDisplayModeId = best.modeId
                window.attributes = attrs
            }
        } catch (_: Throwable) {
        }
    }

    private fun readDisplayPerf(): Map<String, Any> {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val powerSave = pm?.isPowerSaveMode == true
        var curHz = 60.0
        var maxHz = 60.0
        try {
            val disp: Display? = if (Build.VERSION.SDK_INT >= 30) display else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            if (disp != null) {
                curHz = disp.refreshRate.toDouble()
                maxHz = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    disp.supportedModes.maxOfOrNull { it.refreshRate.toDouble() } ?: curHz
                } else {
                    curHz
                }
            }
        } catch (_: Throwable) {
        }
        return mapOf(
            "isPowerSaveMode" to powerSave,
            "refreshRate" to curHz,
            "maxRefreshRate" to maxHz,
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        statusChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        statusChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialDeepLink" -> {
                    deepLinkReady = true
                    result.success(pendingDeepLink)
                    pendingDeepLink = null
                }
                "startVpn" -> {
                    val payload = mapOf(
                        "configJson" to (call.argument<String>("configJson") ?: ""),
                        "country" to (call.argument<String>("country") ?: "ON"),
                        "nodeName" to (call.argument<String>("nodeName") ?: "Nori"),
                        "nodeId" to (call.argument<String>("nodeId") ?: ""),
                        "socksPort" to (call.argument<Int>("socksPort") ?: 10808),
                        "mtu" to (call.argument<Int>("mtu") ?: 1500),
                        "startedAtMs" to (call.argument<Number>("startedAtMs")?.toLong()
                            ?: System.currentTimeMillis()),
                        "islandEnabled" to true,
                        "tunMode" to (call.argument<Boolean>("tunMode") ?: true),
                        "disallowedApps" to (call.argument<String>("disallowedApps") ?: ""),
                    )
                    val wantTun = payload["tunMode"] as? Boolean ?: true
                    val prep = if (wantTun) VpnService.prepare(this) else null
                    if (prep != null) {
                        pendingVpnStart = payload
                        startActivityForResult(prep, reqVpnPermission)
                        result.success("permission_requested")
                    } else {
                        launchVpnService(payload)
                        result.success("started")
                    }
                }

                "stopVpn" -> {
                    FlozVpnService.stop(this)
                    result.success(true)
                }

                "isVpnRunning" -> {
                    result.success(FlozVpnService.running)
                }

                "getVpnState" -> {
                    result.success(FlozVpnService.snapshotMap())
                }

                "getDisplayPerfInfo" -> {
                    result.success(readDisplayPerf())
                }

                "setIslandEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    FlozVpnService.setIslandEnabled(this, enabled)
                    result.success(true)
                }

                "hasOverlayPermission" -> {
                    val ok = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                        Settings.canDrawOverlays(this)
                    result.success(ok)
                }

                "getIslandStatus" -> {
                    val hasOverlay = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                        Settings.canDrawOverlays(this)
                    val canPromote = FlozVpnService.canUseNativeLiveUpdates(this)
                    result.success(
                        mapOf(
                            "apiLevel" to Build.VERSION.SDK_INT,
                            "supportsNative" to (Build.VERSION.SDK_INT >= 36),
                            "canPostPromoted" to canPromote,
                            "hasOverlay" to hasOverlay,
                            "liveUpdateStatus" to FlozVpnService.liveUpdateStatus,
                        ),
                    )
                }

                "openPromotedSettings" -> {
                    var opened = false
                    if (Build.VERSION.SDK_INT >= 36) {
                        try {
                            val i = Intent("android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS").apply {
                                putExtra("android.provider.extra.APP_PACKAGE", packageName)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(i)
                            opened = true
                        } catch (_: Throwable) {
                        }
                    }
                    if (!opened) {
                        try {
                            val i = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(i)
                            opened = true
                        } catch (_: Throwable) {
                        }
                    }
                    result.success(opened)
                }

                "openNotificationSettings" -> {
                    try {
                        val i = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(i)
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }

                "requestOverlayPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                        !Settings.canDrawOverlays(this)
                    ) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName"),
                        )
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                    }
                    result.success(true)
                }

                "openAppInfoSettings" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        startActivity(intent)
                    } catch (_: Throwable) {
                    }
                    result.success(true)
                }

                "openBatterySettings" -> {
                    try {
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        } else {
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            )
                        }
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                    } catch (_: Throwable) {
                        try {
                            val fb = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                            startActivity(fb)
                        } catch (_: Throwable) {
                        }
                    }
                    result.success(true)
                }

                "getSubscriptionDeviceInfo" -> {
                    val rawId = try {
                        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: ""
                    } catch (_: Throwable) {
                        ""
                    }
                    val make = (Build.MANUFACTURER ?: "").trim()
                    val model = (Build.MODEL ?: "").trim()
                    val prettyModel = if (model.startsWith(make, ignoreCase = true)) {
                        model
                    } else {
                        "$make $model".trim()
                    }
                    result.success(
                        mapOf(
                            "deviceOs" to "Android",
                            "osVersion" to (Build.VERSION.RELEASE ?: ""),
                            "deviceModel" to prettyModel.ifEmpty { "Android" },
                            "androidId" to rawId,
                        ),
                    )
                }

                "getInstalledApps" -> {
                    Thread {
                        val apps = try {
                            val pm = packageManager
                            val mainIntent = Intent(Intent.ACTION_MAIN, null).apply {
                                addCategory(Intent.CATEGORY_LAUNCHER)
                            }
                            val resolved = pm.queryIntentActivities(mainIntent, 0)
                            val seen = mutableSetOf<String>()
                            resolved.mapNotNull { ri ->
                                val pkg = ri.activityInfo?.packageName ?: return@mapNotNull null
                                if (pkg == packageName || !seen.add(pkg)) return@mapNotNull null
                                val label = try {
                                    ri.loadLabel(pm).toString().trim()
                                } catch (_: Throwable) {
                                    pkg
                                }
                                mapOf("name" to label.ifEmpty { pkg }, "packageName" to pkg)
                            }.sortedBy { it["name"]?.lowercase().orEmpty() }
                        } catch (_: Throwable) {
                            emptyList()
                        }
                        runOnUiThread {
                            result.success(apps)
                        }
                    }.start()
                }

                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
                    }
                    result.success(true)
                }

                "setPushEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    AnnouncementJobService.setEnabled(this, enabled)
                    result.success(true)
                }

                "markAnnouncementSeen" -> {
                    val id = call.argument<String>("id") ?: ""
                    AnnouncementJobService.markSeen(this, id)
                    result.success(true)
                }

                "checkAnnouncementsNow" -> {
                    AnnouncementJobService.checkNowAsync(this)
                    result.success(true)
                }

                "getUpdatesCacheDir" -> {
                    val dir = File(cacheDir, "updates").apply { mkdirs() }
                    result.success(dir.absolutePath)
                }

                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    val expectedSha = (call.argument<String>("expectedSha256") ?: "").trim().lowercase()
                    val file = File(path)
                    if (!file.exists() || !file.isFile) {
                        result.success("error:APK файл не найден")
                        return@setMethodCallHandler
                    }
                    val allowedDir = File(cacheDir, "updates").canonicalPath
                    if (!file.canonicalPath.startsWith(allowedDir)) {
                        result.success("error:Недопустимый путь к APK")
                        return@setMethodCallHandler
                    }
                    if (expectedSha.length == 64) {
                        val actual = computeSha256(file)
                        if (actual != expectedSha) {
                            file.delete()
                            result.success("error:Контрольная сумма SHA-256 не совпала")
                            return@setMethodCallHandler
                        }
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        val permIntent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName"),
                        )
                        permIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(permIntent)
                        result.success("permission_needed")
                        return@setMethodCallHandler
                    }
                    val uri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        file,
                    )
                    val installIntent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(installIntent)
                    result.success("launched")
                }

                "urlTestNodes" -> {
                    val rawList = call.argument<List<Map<String, Any?>>>("nodes") ?: emptyList()
                    val timeoutMs = (call.argument<Int>("timeoutMs") ?: 5000).coerceIn(1500, 8000)
                    val targetUrl = call.argument<String>("url") ?: "https://www.gstatic.com/generate_204"
                    if (rawList.isEmpty()) {
                        result.success(emptyMap<String, Int>())
                        return@setMethodCallHandler
                    }
                    if (!urlTestBusy.compareAndSet(false, true)) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val scores = try {
                            runXrayUrlTest(rawList, targetUrl, timeoutMs)
                        } catch (_: Throwable) {
                            null
                        } finally {
                            urlTestBusy.set(false)
                        }
                        runOnUiThread {
                            result.success(scores)
                        }
                    }.start()
                }

                "getDeviceInfo" -> {
                    val abis = Build.SUPPORTED_ABIS.joinToString(", ")
                    val perf = readDisplayPerf()
                    result.success(
                        mapOf(
                            "platform" to "Android",
                            "manufacturer" to Build.MANUFACTURER,
                            "brand" to Build.BRAND,
                            "model" to Build.MODEL,
                            "device" to Build.DEVICE,
                            "osVersion" to "Android ${Build.VERSION.RELEASE}",
                            "sdkInt" to Build.VERSION.SDK_INT.toString(),
                            "abis" to abis,
                            "buildDisplay" to Build.DISPLAY,
                            "locale" to Locale.getDefault().toLanguageTag(),
                            "vpnRunning" to FlozVpnService.running.toString(),
                            "powerSave" to perf["isPowerSaveMode"].toString(),
                            "refreshHz" to "%.0f/%.0f".format(
                                perf["refreshRate"] as Double,
                                perf["maxRefreshRate"] as Double,
                            ),
                            "liveUpdate" to FlozVpnService.liveUpdateStatus,
                            "canPostPromoted" to FlozVpnService.canUseNativeLiveUpdates(this).toString(),
                        ),
                    )
                }

                else -> result.notImplemented()
            }
        }

        val filter = IntentFilter(FlozVpnService.ACTION_STATE_BROADCAST)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(vpnStateReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(vpnStateReceiver, filter)
        }
    }

    /**
     * Runs a real multi-outbound URL-test (default gstatic generate_204) through a single
     * temporary libxray.so instance. Works for VLESS/Reality/xHTTP/gRPC/WS, Trojan, VMess,
     * Shadowsocks, and Hysteria2 (UDP/QUIC) even while the main VPN is active.
     */
    private fun runXrayUrlTest(
        items: List<Map<String, Any?>>,
        targetUrl: String,
        timeoutMs: Int,
    ): Map<String, Int>? {
        val xrayBin = File(applicationInfo.nativeLibraryDir, "libxray.so")
        if (!xrayBin.exists()) return null
        if (!xrayBin.canExecute()) xrayBin.setExecutable(true)

        val xrayDir = File(filesDir, "xray").apply { mkdirs() }
        val results = ConcurrentHashMap<String, Int>()
        val validItems = mutableListOf<Triple<String, String, JSONObject>>()
        for (m in items) {
            val id = m["id"]?.toString()?.trim().orEmpty()
            val outRaw = m["outboundJson"]?.toString()?.trim().orEmpty()
            if (id.isEmpty() || outRaw.isEmpty()) continue
            try {
                validItems.add(Triple(id, "n_${validItems.size}", JSONObject(outRaw)))
            } catch (_: Throwable) {
                results[id] = -1
            }
        }
        if (validItems.isEmpty()) return results

        val excludedTags = mutableSetOf<String>()
        var attempts = 0
        while (attempts < 4) {
            attempts += 1
            val active = validItems.filter { !excludedTags.contains(it.second) }
            if (active.isEmpty()) break

            val reserved = mutableListOf<ServerSocket>()
            val ports = mutableListOf<Int>()
            try {
                for (i in active.indices) {
                    val ss = ServerSocket(0, 1, java.net.InetAddress.getByName("127.0.0.1"))
                    reserved.add(ss)
                    ports.add(ss.localPort)
                }
            } finally {
                for (ss in reserved) {
                    try { ss.close() } catch (_: Throwable) {}
                }
            }

            val inbounds = JSONArray()
            val outbounds = JSONArray()
            val rules = JSONArray()
            for ((i, entry) in active.withIndex()) {
                val tag = entry.second
                val inTag = "in_$i"
                val ob = JSONObject(entry.third.toString())
                ob.put("tag", tag)
                outbounds.put(ob)
                inbounds.put(
                    JSONObject()
                        .put("tag", inTag)
                        .put("listen", "127.0.0.1")
                        .put("port", ports[i])
                        .put("protocol", "http")
                        .put("settings", JSONObject().put("allowTransparent", false)),
                )
                rules.put(
                    JSONObject()
                        .put("type", "field")
                        .put("inboundTag", JSONArray().put(inTag))
                        .put("outboundTag", tag),
                )
            }
            outbounds.put(JSONObject().put("tag", "direct").put("protocol", "freedom"))

            val cfg = JSONObject()
                .put("log", JSONObject().put("loglevel", "error"))
                .put("dns", JSONObject().put("queryStrategy", "UseIPv4").put("servers", JSONArray().put("localhost")))
                .put("inbounds", inbounds)
                .put("outbounds", outbounds)
                .put("routing", JSONObject().put("domainStrategy", "AsIs").put("rules", rules))

            val tmpCfg = File(cacheDir, "urltest_${System.currentTimeMillis()}.json")
            tmpCfg.writeText(cfg.toString(), Charsets.UTF_8)
            var proc: Process? = null
            val errBuf = StringBuilder()
            try {
                val pb = ProcessBuilder(xrayBin.absolutePath, "run", "-c", tmpCfg.absolutePath)
                    .directory(xrayDir)
                    .redirectErrorStream(true)
                pb.environment()["XRAY_LOCATION_ASSET"] = xrayDir.absolutePath
                proc = pb.start()
                val pRef = proc
                Thread {
                    try {
                        BufferedReader(InputStreamReader(pRef.inputStream)).use { br ->
                            var line: String?
                            while (br.readLine().also { line = it } != null) {
                                if (errBuf.length < 2000) errBuf.append(line).append('\n')
                            }
                        }
                    } catch (_: Throwable) {
                    }
                }.start()

                // Wait for the last local HTTP inbound to bind (up to 1.8s).
                val checkPort = ports.last()
                val deadline = System.currentTimeMillis() + 1800L
                var ready = false
                while (System.currentTimeMillis() < deadline) {
                    try {
                        pRef.exitValue()
                        break
                    } catch (_: IllegalThreadStateException) {
                    }
                    try {
                        Socket().use { s ->
                            s.connect(InetSocketAddress("127.0.0.1", checkPort), 80)
                            ready = true
                        }
                        if (ready) break
                    } catch (_: Throwable) {
                        Thread.sleep(35)
                    }
                }
                if (!ready) {
                    val m = Regex("""tag\s+(n_\d+)""").find(errBuf.toString())
                    if (m != null && !excludedTags.contains(m.groupValues[1])) {
                        val badTag = m.groupValues[1]
                        excludedTags.add(badTag)
                        active.firstOrNull { it.second == badTag }?.let { results[it.first] = -1 }
                        continue
                    }
                    return null
                }

                val pool = Executors.newFixedThreadPool(minOf(active.size, 12))
                val latch = CountDownLatch(active.size)
                for ((i, entry) in active.withIndex()) {
                    val id = entry.first
                    val port = ports[i]
                    pool.submit {
                        try {
                            results[id] = probeHttpViaProxy(port, targetUrl, timeoutMs)
                        } finally {
                            latch.countDown()
                        }
                    }
                }
                latch.await(timeoutMs.toLong() * 2 + 2000L, TimeUnit.MILLISECONDS)
                pool.shutdownNow()
                break
            } finally {
                if (proc != null) {
                    try {
                        proc.destroy()
                        val end = System.currentTimeMillis() + 350L
                        while (System.currentTimeMillis() < end) {
                            try {
                                proc.exitValue()
                                break
                            } catch (_: IllegalThreadStateException) {
                                Thread.sleep(25)
                            }
                        }
                        if (Build.VERSION.SDK_INT >= 26) {
                            try { proc.exitValue() } catch (_: IllegalThreadStateException) { proc.destroyForcibly() }
                        }
                    } catch (_: Throwable) {
                    }
                }
                try { tmpCfg.delete() } catch (_: Throwable) {}
            }
        }
        return results
    }

    private fun probeHttpViaProxy(port: Int, targetUrl: String, timeoutMs: Int): Int {
        val proxy = Proxy(Proxy.Type.HTTP, InetSocketAddress("127.0.0.1", port))
        // Step 1: Warm-up request establishes TCP/TLS/proxy tunnel and verifies real HTTP 204/200.
        val tWarm = System.nanoTime()
        val warmMs = try {
            val c1 = URL(targetUrl).openConnection(proxy) as HttpURLConnection
            c1.instanceFollowRedirects = false
            c1.connectTimeout = timeoutMs
            c1.readTimeout = timeoutMs
            c1.requestMethod = "GET"
            c1.setRequestProperty("Connection", "keep-alive")
            c1.setRequestProperty("User-Agent", "Nori-Probe/1.0")
            val code1 = c1.responseCode
            try {
                c1.inputStream.use { inp ->
                    val buf = ByteArray(256)
                    while (inp.read(buf) >= 0) {
                    }
                }
            } catch (_: Throwable) {
            }
            if (code1 != 204 && code1 != 200) return -1
            ((System.nanoTime() - tWarm) / 1_000_000L).toInt().coerceIn(1, 9999)
        } catch (_: Throwable) {
            return -1
        }

        // Step 2: Measure pure steady-state RTT over the warmed keep-alive connection (like Mihomo/Clash).
        val tRtt = System.nanoTime()
        return try {
            val c2 = URL(targetUrl).openConnection(proxy) as HttpURLConnection
            c2.instanceFollowRedirects = false
            c2.connectTimeout = timeoutMs
            c2.readTimeout = timeoutMs
            c2.requestMethod = "GET"
            c2.setRequestProperty("Connection", "close")
            c2.setRequestProperty("User-Agent", "Nori-Probe/1.0")
            val code2 = c2.responseCode
            val rtt = ((System.nanoTime() - tRtt) / 1_000_000L).toInt().coerceIn(1, 9999)
            try { c2.disconnect() } catch (_: Throwable) {}
            if (code2 == 204 || code2 == 200) minOf(rtt, warmMs) else warmMs
        } catch (_: Throwable) {
            warmMs
        }
    }

    private fun computeSha256(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun launchVpnService(p: Map<String, Any?>) {
        FlozVpnService.start(
            this,
            configJson = p["configJson"] as? String ?: "",
            country = p["country"] as? String ?: "ON",
            nodeName = p["nodeName"] as? String ?: "Nori",
            nodeId = p["nodeId"] as? String ?: "",
            socksPort = p["socksPort"] as? Int ?: 10808,
            mtu = p["mtu"] as? Int ?: 1500,
            startedAtMs = p["startedAtMs"] as? Long ?: System.currentTimeMillis(),
            islandEnabled = true,
            tunMode = p["tunMode"] as? Boolean ?: true,
            disallowedApps = p["disallowedApps"] as? String ?: "",
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == reqVpnPermission) {
            val payload = pendingVpnStart
            pendingVpnStart = null
            if (resultCode == Activity.RESULT_OK && payload != null) {
                launchVpnService(payload)
            } else {
                statusChannel?.invokeMethod(
                    "onVpnStateChanged",
                    mapOf("state" to "disconnected", "error" to "Разрешение на VPN отклонено"),
                )
            }
        }
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(vpnStateReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }
}
