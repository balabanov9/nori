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
import android.util.Base64
import android.view.Display
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.BufferedReader
import java.io.File
import java.io.InputStream
import java.io.InputStreamReader
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    private val channelName = "org.flozvpn/native_status"
    private val reqVpnPermission = 2041
    private var statusChannel: MethodChannel? = null
    private var pendingVpnStart: Map<String, Any?>? = null
    private val activeUrlTestRunId = AtomicInteger(0)
    private val activeUrlTestProcess = AtomicReference<Process?>(null)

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

                "cancelUrlTest" -> {
                    cancelActiveUrlTest()
                    result.success(true)
                }

                "urlTestNodes" -> {
                    val rawList = call.argument<List<Map<String, Any?>>>("nodes") ?: emptyList()
                    val timeoutMs = (call.argument<Int>("timeoutMs") ?: 3500).coerceIn(1200, 8000)
                    val runId = call.argument<Int>("runId") ?: activeUrlTestRunId.incrementAndGet()
                    if (rawList.isEmpty()) {
                        result.success(emptyMap<String, Int>())
                        return@setMethodCallHandler
                    }
                    val isBatch = rawList.size > 1
                    val effectiveRunId = if (isBatch) {
                        cancelActiveUrlTest()
                        activeUrlTestRunId.set(runId)
                        runId
                    } else {
                        runId
                    }
                    Thread {
                        val scores = try {
                            runXrayUrlTest(
                                items = rawList,
                                timeoutMs = timeoutMs,
                                runId = effectiveRunId,
                                trackActive = isBatch,
                            )
                        } catch (_: Throwable) {
                            null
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

    private fun cancelActiveUrlTest() {
        activeUrlTestRunId.incrementAndGet()
        val proc = activeUrlTestProcess.getAndSet(null)
        if (proc != null) {
            destroyProcessSafely(proc)
        }
    }

    private fun destroyProcessSafely(proc: Process) {
        try {
            proc.destroy()
            val end = System.currentTimeMillis() + 250L
            while (System.currentTimeMillis() < end) {
                try {
                    proc.exitValue()
                    break
                } catch (_: IllegalThreadStateException) {
                    Thread.sleep(20)
                }
            }
            if (Build.VERSION.SDK_INT >= 26) {
                try { proc.exitValue() } catch (_: IllegalThreadStateException) { proc.destroyForcibly() }
            }
        } catch (_: Throwable) {
        }
    }

    private fun emitUrlTestProgress(runId: Int, nodeId: String, pingMs: Int) {
        runOnUiThread {
            statusChannel?.invokeMethod(
                "onUrlTestProgress",
                mapOf("runId" to runId, "id" to nodeId, "pingMs" to pingMs),
            )
        }
    }

    /**
     * FlClashX / Mihomo-style unified-delay URL-test over a single temporary libxray.so instance:
     * - Single local HTTP inbound with per-node `accounts` + `user` routing (1 port instead of N -> instant startup).
     * - Persistent raw TCP `CONNECT` tunnel per node + 2 HTTP/1.1 keep-alive requests on the exact same socket:
     *   req #1 warms up the full proxy tunnel & validates HTTP 204/200; req #2 measures pure steady-state RTT.
     * - Automatic fallback across `www.gstatic.com:80` -> `cp.cloudflare.com:80` -> `www.gstatic.com:443` (TLS).
     * - Streams every node's result live via `onUrlTestProgress` and supports instant cancellation.
     */
    private fun runXrayUrlTest(
        items: List<Map<String, Any?>>,
        timeoutMs: Int,
        runId: Int,
        trackActive: Boolean,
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
                emitUrlTestProgress(runId, id, -1)
            }
        }
        if (validItems.isEmpty()) return results

        val excludedTags = mutableSetOf<String>()
        var attempts = 0
        while (attempts < 4) {
            if (trackActive && activeUrlTestRunId.get() != runId) return results
            attempts += 1
            val active = validItems.filter { !excludedTags.contains(it.second) }
            if (active.isEmpty()) break

            val proxyPort = ServerSocket(0, 1, java.net.InetAddress.getByName("127.0.0.1")).use {
                it.localPort
            }

            val accounts = JSONArray()
            val outbounds = JSONArray()
            val rules = JSONArray()
            for (entry in active) {
                val tag = entry.second
                val ob = JSONObject(entry.third.toString())
                ob.put("tag", tag)
                outbounds.put(ob)
                accounts.put(JSONObject().put("user", tag).put("pass", "p"))
                rules.put(
                    JSONObject()
                        .put("type", "field")
                        .put("inboundTag", JSONArray().put("probe_in"))
                        .put("user", JSONArray().put(tag))
                        .put("outboundTag", tag),
                )
            }
            outbounds.put(JSONObject().put("tag", "direct").put("protocol", "freedom"))

            val inbound = JSONObject()
                .put("tag", "probe_in")
                .put("listen", "127.0.0.1")
                .put("port", proxyPort)
                .put("protocol", "http")
                .put(
                    "settings",
                    JSONObject()
                        .put("accounts", accounts)
                        .put("allowTransparent", false),
                )

            val cfg = JSONObject()
                .put("log", JSONObject().put("loglevel", "error"))
                .put("dns", JSONObject().put("queryStrategy", "UseIPv4").put("servers", JSONArray().put("localhost")))
                .put("inbounds", JSONArray().put(inbound))
                .put("outbounds", outbounds)
                .put("routing", JSONObject().put("domainStrategy", "AsIs").put("rules", rules))

            val tmpCfg = File(cacheDir, "urltest_${runId}_${System.nanoTime()}.json")
            tmpCfg.writeText(cfg.toString(), Charsets.UTF_8)
            var proc: Process? = null
            val errBuf = StringBuilder()
            try {
                val pb = ProcessBuilder(xrayBin.absolutePath, "run", "-c", tmpCfg.absolutePath)
                    .directory(xrayDir)
                    .redirectErrorStream(true)
                pb.environment()["XRAY_LOCATION_ASSET"] = xrayDir.absolutePath
                pb.environment()["GOMEMLIMIT"] = "64MiB"
                pb.environment()["GOGC"] = "50"
                proc = pb.start()
                if (trackActive) {
                    activeUrlTestProcess.set(proc)
                    if (activeUrlTestRunId.get() != runId) return results
                }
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

                // Poll single local port every 15 ms (typical startup ~40–90 ms).
                val deadline = System.currentTimeMillis() + 1800L
                var ready = false
                while (System.currentTimeMillis() < deadline) {
                    if (trackActive && activeUrlTestRunId.get() != runId) return results
                    try {
                        pRef.exitValue()
                        break
                    } catch (_: IllegalThreadStateException) {
                    }
                    try {
                        Socket().use { s ->
                            s.connect(InetSocketAddress("127.0.0.1", proxyPort), 60)
                            ready = true
                        }
                        if (ready) break
                    } catch (_: Throwable) {
                        Thread.sleep(15)
                    }
                }
                if (!ready) {
                    val m = Regex("""tag\s+(n_\d+)""").find(errBuf.toString())
                    if (m != null && !excludedTags.contains(m.groupValues[1])) {
                        val badTag = m.groupValues[1]
                        excludedTags.add(badTag)
                        active.firstOrNull { it.second == badTag }?.let {
                            results[it.first] = -1
                            emitUrlTestProgress(runId, it.first, -1)
                        }
                        continue
                    }
                    return null
                }

                val concurrency = minOf(active.size, 16)
                val pool = Executors.newFixedThreadPool(concurrency)
                val latch = CountDownLatch(active.size)
                for (entry in active) {
                    val id = entry.first
                    val tag = entry.second
                    pool.submit {
                        try {
                            if (trackActive && activeUrlTestRunId.get() != runId) return@submit
                            val ms = probeUnifiedDelay(proxyPort, tag, timeoutMs) {
                                trackActive && activeUrlTestRunId.get() != runId
                            }
                            if (!trackActive || activeUrlTestRunId.get() == runId) {
                                results[id] = ms
                                emitUrlTestProgress(runId, id, ms)
                            }
                        } finally {
                            latch.countDown()
                        }
                    }
                }
                val batches = (active.size + concurrency - 1) / concurrency
                val totalWaitMs = minOf(30_000L, batches.toLong() * (timeoutMs.toLong() + 400L) + 2000L)
                val waitEnd = System.currentTimeMillis() + totalWaitMs
                while (latch.count > 0 && System.currentTimeMillis() < waitEnd) {
                    if (trackActive && activeUrlTestRunId.get() != runId) break
                    latch.await(120L, TimeUnit.MILLISECONDS)
                }
                pool.shutdownNow()
                break
            } finally {
                if (proc != null) {
                    if (trackActive) activeUrlTestProcess.compareAndSet(proc, null)
                    destroyProcessSafely(proc)
                }
                try { tmpCfg.delete() } catch (_: Throwable) {}
            }
        }
        return results
    }

    /**
     * Measures true Mihomo/FlClashX-style unified delay through the Xray HTTP inbound:
     * 1) Fast HTTP CONNECT tunnel to port 80 (`www.gstatic.com`, fallback `cp.cloudflare.com`).
     * 2) Request #1 warms up the outbound proxy & verifies HTTP 204/200.
     * 3) Request #2 on the exact same open socket measures pure steady-state RTT.
     * 4) If port 80 is blocked quickly on the exit node, falls back to HTTPS (`www.gstatic.com:443`).
     */
    private fun probeUnifiedDelay(
        proxyPort: Int,
        userTag: String,
        timeoutMs: Int,
        isCancelled: () -> Boolean,
    ): Int {
        val startedAt = System.currentTimeMillis()
        val auth = Base64.encodeToString("$userTag:p".toByteArray(Charsets.UTF_8), Base64.NO_WRAP)

        // Primary: gstatic HTTP/1.1 over persistent CONNECT tunnel (zero TLS-in-TLS penalty)
        val primary = probeConnectTarget(
            proxyPort = proxyPort,
            authHeader = auth,
            targetHost = "www.gstatic.com",
            targetPort = 80,
            path = "/generate_204",
            useTls = false,
            timeoutMs = timeoutMs,
            isCancelled = isCancelled,
        )
        if (primary > 0) return primary
        if (isCancelled()) return -1

        // Only try fallbacks if the first probe failed quickly (e.g. exit blocks gstatic or port 80),
        // never double-timeout a dead server.
        val remaining1 = timeoutMs - (System.currentTimeMillis() - startedAt).toInt()
        if (remaining1 < 850) return -1

        val cf = probeConnectTarget(
            proxyPort = proxyPort,
            authHeader = auth,
            targetHost = "cp.cloudflare.com",
            targetPort = 80,
            path = "/generate_204",
            useTls = false,
            timeoutMs = remaining1,
            isCancelled = isCancelled,
        )
        if (cf > 0) return cf
        if (isCancelled()) return -1

        val remaining2 = timeoutMs - (System.currentTimeMillis() - startedAt).toInt()
        if (remaining2 < 900) return -1

        return probeConnectTarget(
            proxyPort = proxyPort,
            authHeader = auth,
            targetHost = "www.gstatic.com",
            targetPort = 443,
            path = "/generate_204",
            useTls = true,
            timeoutMs = remaining2,
            isCancelled = isCancelled,
        )
    }

    private fun probeConnectTarget(
        proxyPort: Int,
        authHeader: String,
        targetHost: String,
        targetPort: Int,
        path: String,
        useTls: Boolean,
        timeoutMs: Int,
        isCancelled: () -> Boolean,
    ): Int {
        var rawSock: Socket? = null
        var activeSock: Socket? = null
        try {
            if (isCancelled()) return -1
            rawSock = Socket().apply {
                tcpNoDelay = true
                connect(InetSocketAddress("127.0.0.1", proxyPort), minOf(timeoutMs, 1000))
                soTimeout = timeoutMs
            }

            val connectReq = "CONNECT $targetHost:$targetPort HTTP/1.1\r\n" +
                "Host: $targetHost:$targetPort\r\n" +
                "Proxy-Authorization: Basic $authHeader\r\n" +
                "Proxy-Connection: Keep-Alive\r\n\r\n"
            val rawOut = rawSock.getOutputStream()
            val rawIn = BufferedInputStream(rawSock.getInputStream(), 2048)

            val tWarmStart = System.nanoTime()
            rawOut.write(connectReq.toByteArray(Charsets.US_ASCII))
            rawOut.flush()

            val connectCode = readHttpResponseStatusAndDrain(rawIn)
            if (connectCode != 200) return -1

            val ioIn: InputStream
            val ioOut = if (useTls) {
                val sslFactory = SSLSocketFactory.getDefault() as SSLSocketFactory
                val ssl = sslFactory.createSocket(rawSock, targetHost, targetPort, true) as SSLSocket
                ssl.soTimeout = timeoutMs
                ssl.tcpNoDelay = true
                ssl.startHandshake()
                activeSock = ssl
                ioIn = BufferedInputStream(ssl.inputStream, 2048)
                ssl.outputStream
            } else {
                activeSock = rawSock
                ioIn = rawIn
                rawOut
            }

            // Step 1: Warm-up request validates full proxy tunnel + real internet HTTP 204/200.
            val req1 = "GET $path HTTP/1.1\r\n" +
                "Host: $targetHost\r\n" +
                "User-Agent: Nori-Probe/1.0\r\n" +
                "Connection: keep-alive\r\n\r\n"
            ioOut.write(req1.toByteArray(Charsets.US_ASCII))
            ioOut.flush()

            val code1 = readHttpResponseStatusAndDrain(ioIn)
            if (code1 != 204 && code1 != 200) return -1
            val warmMs = ((System.nanoTime() - tWarmStart) / 1_000_000L).toInt().coerceIn(1, 9999)
            if (isCancelled()) return warmMs

            // Step 2: Unified delay — pure steady-state RTT over the exact same open socket!
            val req2 = "GET $path HTTP/1.1\r\n" +
                "Host: $targetHost\r\n" +
                "User-Agent: Nori-Probe/1.0\r\n" +
                "Connection: close\r\n\r\n"
            activeSock.soTimeout = minOf(timeoutMs, 2400)
            val tRtt = System.nanoTime()
            ioOut.write(req2.toByteArray(Charsets.US_ASCII))
            ioOut.flush()

            val code2 = readHttpStatusOnly(ioIn)
            val rttMs = ((System.nanoTime() - tRtt) / 1_000_000L).toInt().coerceIn(1, 9999)
            return if (code2 == 204 || code2 == 200) minOf(rttMs, warmMs) else warmMs
        } catch (_: Throwable) {
            return -1
        } finally {
            try { activeSock?.close() } catch (_: Throwable) {}
            if (activeSock !== rawSock) {
                try { rawSock?.close() } catch (_: Throwable) {}
            }
        }
    }

    private fun readAsciiLine(input: InputStream): String? {
        val sb = StringBuilder(64)
        while (true) {
            val b = input.read()
            if (b == -1) return if (sb.isEmpty()) null else sb.toString()
            if (b == '\n'.code) {
                if (sb.isNotEmpty() && sb[sb.length - 1] == '\r') {
                    sb.setLength(sb.length - 1)
                }
                return sb.toString()
            }
            if (sb.length < 1024) sb.append(b.toChar())
        }
    }

    private fun parseHttpStatusCode(statusLine: String?): Int {
        if (statusLine == null || !statusLine.startsWith("HTTP/")) return -1
        val sp1 = statusLine.indexOf(' ')
        if (sp1 < 0 || sp1 + 4 > statusLine.length) return -1
        return statusLine.substring(sp1 + 1, sp1 + 4).toIntOrNull() ?: -1
    }

    private fun readHttpStatusOnly(input: InputStream): Int {
        return parseHttpStatusCode(readAsciiLine(input))
    }

    private fun readHttpResponseStatusAndDrain(input: InputStream): Int {
        val code = parseHttpStatusCode(readAsciiLine(input))
        if (code < 0) return -1
        var contentLength = 0
        while (true) {
            val line = readAsciiLine(input) ?: break
            if (line.isEmpty()) break
            if (line.startsWith("Content-Length:", ignoreCase = true)) {
                contentLength = line.substring(15).trim().toIntOrNull() ?: 0
            }
        }
        if (contentLength > 0 && code != 204 && code != 304) {
            var rem = minOf(contentLength, 8192)
            val buf = ByteArray(256)
            while (rem > 0) {
                val n = input.read(buf, 0, minOf(buf.size, rem))
                if (n <= 0) break
                rem -= n
            }
        }
        return code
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
        cancelActiveUrlTest()
        try {
            unregisterReceiver(vpnStateReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }
}
