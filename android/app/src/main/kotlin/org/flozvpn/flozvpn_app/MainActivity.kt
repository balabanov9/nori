package org.flozvpn.flozvpn_app

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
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
import java.io.BufferedInputStream
import java.io.BufferedReader
import java.io.DataInputStream
import java.io.File
import java.io.InputStream
import java.io.InputStreamReader
import java.net.Inet4Address
import java.net.InetAddress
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
    private var pendingQuickConnect = false

    private fun receiveDeepLink(source: Intent) {
        if (source.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        if (source.action == NoriTileService.ACTION_QUICK_CONNECT || source.getBooleanExtra("quickConnect", false)) {
            if (deepLinkReady) {
                statusChannel?.invokeMethod("onQuickConnect", true)
            } else {
                pendingQuickConnect = true
            }
            return
        }
        if (source.action != Intent.ACTION_VIEW ||
            !source.scheme.equals("nori", ignoreCase = true)) return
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
                    if (pendingQuickConnect) {
                        pendingQuickConnect = false
                        statusChannel?.invokeMethod("onQuickConnect", true)
                    }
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

                "getLocalProxyInfo" -> {
                    result.success(FlozVpnService.localProxyMap())
                }

                "getTrafficStats" -> {
                    result.success(FlozVpnService.trafficStatsMap())
                }

                "getCoreLogs" -> {
                    result.success(FlozVpnService.getCoreLogs())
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

                "openVpnSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_VPN_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                    } catch (_: Throwable) {
                        try {
                            val fallback = Intent(Settings.ACTION_WIRELESS_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(fallback)
                        } catch (_: Throwable) {
                        }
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
                    if (!Regex("^[0-9a-f]{64}$").matches(expectedSha)) {
                        file.delete()
                        result.success("error:Обновление отклонено: отсутствует корректный SHA-256")
                        return@setMethodCallHandler
                    }
                    val actual = computeSha256(file)
                    if (actual != expectedSha) {
                        file.delete()
                        result.success("error:Контрольная сумма SHA-256 не совпала")
                        return@setMethodCallHandler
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
                    val timeoutMs = (call.argument<Int>("timeoutMs") ?: 5000).coerceIn(1500, 10000)
                    val fragmentMode = (call.argument<String>("fragmentMode") ?: "off").trim().lowercase()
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
                                fragmentMode = fragmentMode,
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

    private fun findBestPhysicalNetwork(): Network? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val active = cm.activeNetwork
            val activeCaps = if (active != null) cm.getNetworkCapabilities(active) else null
            if (active != null &&
                activeCaps != null &&
                activeCaps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN) &&
                activeCaps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            ) {
                active
            } else {
                @Suppress("DEPRECATION")
                cm.allNetworks.firstOrNull { net ->
                    val caps = cm.getNetworkCapabilities(net)
                    caps != null &&
                        caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN) &&
                        caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                }
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun resolvePhysicalIpv4Dns(network: Network?): String {
        val fallback = "77.88.8.8"
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return fallback
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val targetNet = network ?: findBestPhysicalNetwork() ?: return fallback
            val lp = cm.getLinkProperties(targetNet) ?: return fallback
            lp.dnsServers
                .filterIsInstance<Inet4Address>()
                .mapNotNull { it.hostAddress }
                .firstOrNull { ip ->
                    ip.isNotBlank() &&
                        !ip.startsWith("127.") &&
                        !ip.startsWith("198.18.") &&
                        !ip.startsWith("0.")
                } ?: fallback
        } catch (_: Throwable) {
            fallback
        }
    }

    private fun isDomainHost(host: String): Boolean {
        if (host.isBlank() || host.contains(':')) return false
        return !Regex("""^\d{1,3}(?:\.\d{1,3}){3}$""").matches(host)
    }

    private fun extractOutboundHost(ob: JSONObject): String {
        val settings = ob.optJSONObject("settings") ?: return ""
        val vnext = settings.optJSONArray("vnext")
        if (vnext != null && vnext.length() > 0) {
            val first = vnext.optJSONObject(0)
            val addr = first?.optString("address").orEmpty().ifEmpty { first?.optString("server").orEmpty() }
            if (addr.isNotBlank()) return addr.trim()
        }
        val servers = settings.optJSONArray("servers")
        if (servers != null && servers.length() > 0) {
            val first = servers.optJSONObject(0)
            val addr = first?.optString("address").orEmpty().ifEmpty { first?.optString("server").orEmpty() }
            if (addr.isNotBlank()) return addr.trim()
        }
        val flat = settings.optString("address").ifEmpty { settings.optString("server") }
        return flat.trim()
    }

    /**
     * Pre-resolves unique proxy server domain names using Android's physical network
     * resolver (`NET_CAPABILITY_NOT_VPN`) so Xray-core's internal DNS hits an in-memory
     * `dns.hosts` map in <0.1 ms with zero `/etc/resolv.conf` / `127.0.0.1:53` failures
     * and zero DNS latency skewing ping numbers.
     */
    private fun preResolveHosts(domains: Set<String>, physicalNet: Network?): Map<String, String> {
        if (domains.isEmpty()) return emptyMap()
        val resolved = ConcurrentHashMap<String, String>()
        val list = domains.toList()
        val workers = minOf(list.size, 8)
        val pool = Executors.newFixedThreadPool(workers)
        val latch = CountDownLatch(list.size)
        for (domain in list) {
            pool.submit {
                try {
                    val addrs: Array<InetAddress> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && physicalNet != null) {
                        try {
                            physicalNet.getAllByName(domain)
                        } catch (_: Throwable) {
                            InetAddress.getAllByName(domain)
                        }
                    } else {
                        InetAddress.getAllByName(domain)
                    }
                    val ipv4 = addrs.firstOrNull { it is Inet4Address }?.hostAddress
                    if (!ipv4.isNullOrBlank() && !ipv4.startsWith("127.") && !ipv4.startsWith("198.18.")) {
                        resolved[domain] = ipv4
                    }
                } catch (_: Throwable) {
                } finally {
                    latch.countDown()
                }
            }
        }
        try {
            latch.await(1500L, TimeUnit.MILLISECONDS)
        } catch (_: InterruptedException) {
        } finally {
            pool.shutdownNow()
        }
        return resolved
    }

    /**
     * Xray-core real-delay engine (v2rayNG / Mihomo unified-delay best practices):
     * - Physical Android DNS + pre-resolved `dns.hosts` (eliminates Android Go `/etc/resolv.conf`
     *   `127.0.0.1:53` ECONNREFUSED bug when `sockopt.domainStrategy = UseIPv4`).
     * - `"direct"` placed FIRST in `outbounds[0]` + explicit `dns_out -> direct` rule (prevents
     *   Xray internal DNS routing loops through `n_0`).
     * - Single local SOCKS5 inbound (`auth: password`) with per-node `user` routing: pure
     *   transparent TCP stream without HTTP proxy header quirks.
     * - Optional `fragment` / `fragment-reality` outbounds matching user's anti-DPI setting.
     * - Automatic binary bisection if a malformed node breaks Xray boot (never silently falls
     *   back to fake TCPing for the rest of the subscription).
     * - Strict HTTP 204 unified delay against `cp.cloudflare.com:80` -> `www.gstatic.com:80` ->
     *   `cp.cloudflare.com:443` (TLS): req #1 warms up & validates real proxy exit; req #2 on
     *   the same open keep-alive socket measures true 1-RTT steady-state ping.
     */
    private fun runXrayUrlTest(
        items: List<Map<String, Any?>>,
        timeoutMs: Int,
        fragmentMode: String,
        runId: Int,
        trackActive: Boolean,
    ): Map<String, Int>? {
        val xrayBin = File(applicationInfo.nativeLibraryDir, "libxray.so")
        if (!xrayBin.exists()) return null
        if (!xrayBin.canExecute()) xrayBin.setExecutable(true)

        val xrayDir = File(filesDir, "xray").apply { mkdirs() }
        val results = ConcurrentHashMap<String, Int>()
        val validItems = mutableListOf<Triple<String, String, JSONObject>>()
        val domainsToResolve = mutableSetOf<String>()

        for (m in items) {
            val id = m["id"]?.toString()?.trim().orEmpty()
            val outRaw = m["outboundJson"]?.toString()?.trim().orEmpty()
            if (id.isEmpty() || outRaw.isEmpty()) continue
            try {
                val ob = JSONObject(outRaw)
                val host = extractOutboundHost(ob)
                if (isDomainHost(host)) domainsToResolve.add(host)
                validItems.add(Triple(id, "n_${validItems.size}", ob))
            } catch (_: Throwable) {
                results[id] = -1
                emitUrlTestProgress(runId, id, -1)
            }
        }
        if (validItems.isEmpty()) return results

        val physicalNet = findBestPhysicalNetwork()
        val physicalDns = resolvePhysicalIpv4Dns(physicalNet)
        val resolvedHosts = preResolveHosts(domainsToResolve, physicalNet)

        runXrayUrlTestChunk(
            xrayBin = xrayBin,
            xrayDir = xrayDir,
            chunk = validItems,
            physicalDns = physicalDns,
            resolvedHosts = resolvedHosts,
            fragmentMode = fragmentMode,
            timeoutMs = timeoutMs,
            runId = runId,
            trackActive = trackActive,
            results = results,
            depth = 0,
        )
        return results
    }

    private fun runXrayUrlTestChunk(
        xrayBin: File,
        xrayDir: File,
        chunk: List<Triple<String, String, JSONObject>>,
        physicalDns: String,
        resolvedHosts: Map<String, String>,
        fragmentMode: String,
        timeoutMs: Int,
        runId: Int,
        trackActive: Boolean,
        results: ConcurrentHashMap<String, Int>,
        depth: Int,
    ) {
        if (chunk.isEmpty()) return
        if (trackActive && activeUrlTestRunId.get() != runId) return

        val excludedTags = mutableSetOf<String>()
        var attempts = 0
        while (attempts < 4) {
            if (trackActive && activeUrlTestRunId.get() != runId) return
            attempts += 1
            val active = chunk.filter { !excludedTags.contains(it.second) }
            if (active.isEmpty()) return

            val proxyHost = run {
                val rnd = java.security.SecureRandom()
                var picked = "127.0.0.1"
                for (i in 0 until 4) {
                    val cand = "127.${2 + rnd.nextInt(252)}.${1 + rnd.nextInt(253)}.${2 + rnd.nextInt(252)}"
                    try {
                        ServerSocket(0, 1, InetAddress.getByName(cand)).use {
                            picked = cand
                            break
                        }
                    } catch (_: Throwable) {}
                }
                picked
            }
            val proxyPort = ServerSocket(0, 1, InetAddress.getByName(proxyHost)).use {
                it.localPort
            }

            val useFrag = fragmentMode == "soft" || fragmentMode == "strong"
            val isStrongFrag = fragmentMode == "strong"
            var needTlsFrag = false
            var needRealityFrag = false

            val accounts = JSONArray()
            val nodeOutbounds = mutableListOf<JSONObject>()
            val rules = JSONArray()

            // Explicit rule: Xray internal DNS queries ALWAYS go direct (never through a proxy node!)
            rules.put(
                JSONObject()
                    .put("type", "field")
                    .put("inboundTag", JSONArray().put("dns_out"))
                    .put("outboundTag", "direct"),
            )

            for (entry in active) {
                val tag = entry.second
                val ob = JSONObject(entry.third.toString())
                ob.put("tag", tag)

                val proto = ob.optString("protocol").lowercase()
                val stream = ob.optJSONObject("streamSettings")
                if (stream != null) {
                    stream.optJSONObject("tlsSettings")?.remove("allowInsecure")
                    val net = stream.optString("network", "tcp").lowercase()
                    val sec = stream.optString("security", "none").lowercase()
                    val sockopt = stream.optJSONObject("sockopt")
                    if (sockopt != null) {
                        val dp = sockopt.optString("dialerProxy").trim()
                        if (dp.isNotEmpty() && dp != "fragment" && dp != "fragment-reality") {
                            sockopt.remove("dialerProxy")
                        }
                    }
                    val canFrag = useFrag &&
                        proto != "hysteria" && proto != "hysteria2" && proto != "wireguard" &&
                        net != "hysteria" && net != "quic" && net != "kcp" &&
                        (sec == "tls" || sec == "reality")
                    if (canFrag) {
                        val targetSockopt = sockopt ?: JSONObject().also { stream.put("sockopt", it) }
                        if (targetSockopt.optString("dialerProxy").isEmpty()) {
                            if (sec == "reality") {
                                targetSockopt.put("dialerProxy", "fragment-reality")
                                needRealityFrag = true
                            } else {
                                targetSockopt.put("dialerProxy", "fragment")
                                needTlsFrag = true
                            }
                        }
                    }
                }

                nodeOutbounds.add(ob)
                accounts.put(JSONObject().put("user", tag).put("pass", "p"))
                rules.put(
                    JSONObject()
                        .put("type", "field")
                        .put("inboundTag", JSONArray().put("probe_in"))
                        .put("user", JSONArray().put(tag))
                        .put("outboundTag", tag),
                )
            }

            // CRITICAL Xray-core rule: outbounds[0] is the default outbound.
            // Place "direct" FIRST so unmatched traffic / internal DNS never loops into n_0!
            val outbounds = JSONArray()
            outbounds.put(
                JSONObject()
                    .put("tag", "direct")
                    .put("protocol", "freedom")
                    .put("settings", JSONObject().put("domainStrategy", "UseIPv4")),
            )
            if (needTlsFrag) {
                outbounds.put(
                    JSONObject()
                        .put("tag", "fragment")
                        .put("protocol", "freedom")
                        .put(
                            "settings",
                            JSONObject()
                                .put("domainStrategy", "UseIPv4")
                                .put(
                                    "fragment",
                                    JSONObject()
                                        .put("packets", "tlshello")
                                        .put("length", if (isStrongFrag) "1-3" else "10-20")
                                        .put("interval", if (isStrongFrag) "5-15" else "10-20"),
                                ),
                        )
                        .put(
                            "streamSettings",
                            JSONObject().put(
                                "sockopt",
                                JSONObject()
                                    .put("domainStrategy", "UseIPv4")
                                    .put("tcpNoDelay", true),
                            ),
                        ),
                )
            }
            if (needRealityFrag) {
                outbounds.put(
                    JSONObject()
                        .put("tag", "fragment-reality")
                        .put("protocol", "freedom")
                        .put(
                            "settings",
                            JSONObject()
                                .put("domainStrategy", "UseIPv4")
                                .put(
                                    "fragment",
                                    JSONObject()
                                        .put("packets", "1-3")
                                        .put("length", if (isStrongFrag) "5-15" else "10-20")
                                        .put("interval", if (isStrongFrag) "5-10" else "10-20"),
                                ),
                        )
                        .put(
                            "streamSettings",
                            JSONObject().put(
                                "sockopt",
                                JSONObject()
                                    .put("domainStrategy", "UseIPv4")
                                    .put("tcpNoDelay", true),
                            ),
                        ),
                )
            }
            for (ob in nodeOutbounds) {
                outbounds.put(ob)
            }

            val dnsServers = JSONArray()
            val seenDns = mutableSetOf<String>()
            for (s in listOf(physicalDns, "77.88.8.8", "1.1.1.1", "8.8.8.8")) {
                if (s.isNotBlank() && seenDns.add(s)) dnsServers.put(s)
            }
            val hostsJson = JSONObject()
            for ((host, ip) in resolvedHosts) {
                hostsJson.put(host, ip)
            }
            val dnsObj = JSONObject()
                .put("tag", "dns_out")
                .put("queryStrategy", "UseIPv4")
                .put("disableCache", false)
                .put("servers", dnsServers)
            if (hostsJson.length() > 0) {
                dnsObj.put("hosts", hostsJson)
            }

            val inbound = JSONObject()
                .put("tag", "probe_in")
                .put("listen", proxyHost)
                .put("port", proxyPort)
                .put("protocol", "socks")
                .put(
                    "settings",
                    JSONObject()
                        .put("auth", "password")
                        .put("accounts", accounts)
                        .put("udp", false)
                        .put("userLevel", 0),
                )

            val policy = JSONObject().put(
                "levels",
                JSONObject().put(
                    "0",
                    JSONObject()
                        .put("handshake", 4)
                        .put("connIdle", 15)
                        .put("uplinkOnly", 1)
                        .put("downlinkOnly", 1)
                        .put("bufferSize", 64),
                ),
            )

            val cfg = JSONObject()
                .put("log", JSONObject().put("loglevel", "error"))
                .put("policy", policy)
                .put("dns", dnsObj)
                .put("inbounds", JSONArray().put(inbound))
                .put("outbounds", outbounds)
                .put("routing", JSONObject().put("domainStrategy", "AsIs").put("rules", rules))

            val tmpCfg = File(cacheDir, "urltest_${runId}_${depth}_${System.nanoTime()}.json")
            tmpCfg.writeText(cfg.toString(), Charsets.UTF_8)
            var proc: Process? = null
            val errBuf = StringBuilder()
            try {
                val pb = ProcessBuilder(xrayBin.absolutePath, "run", "-c", tmpCfg.absolutePath)
                    .directory(xrayDir)
                    .redirectErrorStream(true)
                pb.environment()["XRAY_LOCATION_ASSET"] = xrayDir.absolutePath
                pb.environment()["GOMEMLIMIT"] = "96MiB"
                pb.environment()["GOGC"] = "70"
                proc = pb.start()
                if (trackActive) {
                    activeUrlTestProcess.set(proc)
                    if (activeUrlTestRunId.get() != runId) return
                }
                val pRef = proc
                Thread {
                    try {
                        BufferedReader(InputStreamReader(pRef.inputStream)).use { br ->
                            var line: String?
                            while (br.readLine().also { line = it } != null) {
                                if (errBuf.length < 3000) errBuf.append(line).append('\n')
                            }
                        }
                    } catch (_: Throwable) {
                    }
                }.start()

                val deadline = System.currentTimeMillis() + 4500L
                var ready = false
                while (System.currentTimeMillis() < deadline) {
                    if (trackActive && activeUrlTestRunId.get() != runId) return
                    try {
                        pRef.exitValue()
                        break
                    } catch (_: IllegalThreadStateException) {
                    }
                    try {
                        Socket().use { s ->
                            s.connect(InetSocketAddress(proxyHost, proxyPort), 80)
                            ready = true
                        }
                        if (ready) break
                    } catch (_: Throwable) {
                        Thread.sleep(20)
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
                    // Isolate malformed node via binary bisection instead of failing the entire batch.
                    if (active.size > 1 && depth < 6) {
                        destroyProcessSafely(pRef)
                        if (trackActive) activeUrlTestProcess.compareAndSet(pRef, null)
                        proc = null
                        val mid = active.size / 2
                        runXrayUrlTestChunk(
                            xrayBin, xrayDir, active.subList(0, mid), physicalDns, resolvedHosts,
                            fragmentMode, timeoutMs, runId, trackActive, results, depth + 1,
                        )
                        runXrayUrlTestChunk(
                            xrayBin, xrayDir, active.subList(mid, active.size), physicalDns, resolvedHosts,
                            fragmentMode, timeoutMs, runId, trackActive, results, depth + 1,
                        )
                        return
                    }
                    for (entry in active) {
                        results[entry.first] = -1
                        emitUrlTestProgress(runId, entry.first, -1)
                    }
                    return
                }

                // 6 concurrent workers + subtle organic stagger prevents LTE radio choking
                // and avoids firing a synchronized 50-connection burst signature on DPI/TSPU.
                val concurrency = minOf(active.size, 6)
                val pool = Executors.newFixedThreadPool(concurrency)
                val latch = CountDownLatch(active.size)
                for ((idx, entry) in active.withIndex()) {
                    val id = entry.first
                    val tag = entry.second
                    val staggerMs = if (idx in 1..5) (idx * 25L) else 0L
                    pool.submit {
                        try {
                            if (staggerMs > 0L) Thread.sleep(staggerMs)
                            if (trackActive && activeUrlTestRunId.get() != runId) return@submit
                            val ms = probeUnifiedDelay(proxyHost, proxyPort, tag, timeoutMs) {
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
                val totalWaitMs = minOf(45_000L, batches.toLong() * (timeoutMs.toLong() + 500L) + 3000L)
                val waitEnd = System.currentTimeMillis() + totalWaitMs
                while (latch.count > 0 && System.currentTimeMillis() < waitEnd) {
                    if (trackActive && activeUrlTestRunId.get() != runId) break
                    latch.await(120L, TimeUnit.MILLISECONDS)
                }
                pool.shutdownNow()
                return
            } finally {
                if (proc != null) {
                    if (trackActive) activeUrlTestProcess.compareAndSet(proc, null)
                    destroyProcessSafely(proc)
                }
                try { tmpCfg.delete() } catch (_: Throwable) {}
            }
        }
    }

    /**
     * Measures true unified delay through Xray's SOCKS5 inbound:
     * 1) Primary: `cp.cloudflare.com:80/generate_204` (Cloudflare Anycast is <2 ms from every
     *    major VPN datacenter, guarantees HTTP 204 + keep-alive, and never rate-limits exits).
     * 2) Fallback 1: `www.gstatic.com:80/generate_204`.
     * 3) Fallback 2 (if port 80 is blocked on exit): `cp.cloudflare.com:443/generate_204` (TLS;
     *    Step 1 completes TLS + validates 204, Step 2 measures pure 1-RTT over the open TLS socket).
     */
    private fun probeUnifiedDelay(
        proxyHost: String,
        proxyPort: Int,
        userTag: String,
        timeoutMs: Int,
        isCancelled: () -> Boolean,
    ): Int {
        val deadlineMs = System.currentTimeMillis() + timeoutMs.toLong()

        val cf80 = probeSocksTarget(
            proxyHost = proxyHost,
            proxyPort = proxyPort,
            userTag = userTag,
            targetHost = "cp.cloudflare.com",
            targetPort = 80,
            path = "/generate_204",
            useTls = false,
            deadlineMs = deadlineMs,
            isCancelled = isCancelled,
        )
        if (cf80 > 0) return cf80
        if (isCancelled()) return -1

        // Only try fallbacks if primary failed fast (e.g. exit blocks Cloudflare or port 80).
        if (deadlineMs - System.currentTimeMillis() < 1100L) return -1

        val gstatic80 = probeSocksTarget(
            proxyHost = proxyHost,
            proxyPort = proxyPort,
            userTag = userTag,
            targetHost = "www.gstatic.com",
            targetPort = 80,
            path = "/generate_204",
            useTls = false,
            deadlineMs = deadlineMs,
            isCancelled = isCancelled,
        )
        if (gstatic80 > 0) return gstatic80
        if (isCancelled()) return -1

        if (deadlineMs - System.currentTimeMillis() < 1200L) return -1

        return probeSocksTarget(
            proxyHost = proxyHost,
            proxyPort = proxyPort,
            userTag = userTag,
            targetHost = "cp.cloudflare.com",
            targetPort = 443,
            path = "/generate_204",
            useTls = true,
            deadlineMs = deadlineMs,
            isCancelled = isCancelled,
        )
    }

    private fun probeSocksTarget(
        proxyHost: String,
        proxyPort: Int,
        userTag: String,
        targetHost: String,
        targetPort: Int,
        path: String,
        useTls: Boolean,
        deadlineMs: Long,
        isCancelled: () -> Boolean,
    ): Int {
        var rawSock: Socket? = null
        var activeSock: Socket? = null
        try {
            if (isCancelled()) return -1
            fun remainingMs(): Int = (deadlineMs - System.currentTimeMillis()).toInt()
            val initRem = remainingMs()
            if (initRem < 300) return -1

            rawSock = Socket().apply {
                tcpNoDelay = true
                connect(InetSocketAddress(proxyHost, proxyPort), minOf(initRem, 800))
                soTimeout = initRem
            }

            val rawOut = rawSock.getOutputStream()
            val rawIn = BufferedInputStream(rawSock.getInputStream(), 2048)
            val dataIn = DataInputStream(rawIn)

            // RFC 1928: greeting (VER=5, NMETHODS=1, METHOD=0x02 username/password)
            rawOut.write(byteArrayOf(0x05, 0x01, 0x02))
            rawOut.flush()
            val greetReply = ByteArray(2)
            dataIn.readFully(greetReply)
            if (greetReply[0] != 0x05.toByte() || greetReply[1] != 0x02.toByte()) return -1

            // RFC 1929: username/password auth (routes to outbound matching userTag)
            val uBytes = userTag.toByteArray(Charsets.US_ASCII)
            val pBytes = byteArrayOf('p'.code.toByte())
            val authReq = ByteArray(3 + uBytes.size + pBytes.size)
            authReq[0] = 0x01
            authReq[1] = uBytes.size.toByte()
            System.arraycopy(uBytes, 0, authReq, 2, uBytes.size)
            authReq[2 + uBytes.size] = pBytes.size.toByte()
            System.arraycopy(pBytes, 0, authReq, 3 + uBytes.size, pBytes.size)
            rawOut.write(authReq)
            rawOut.flush()
            val authReply = ByteArray(2)
            dataIn.readFully(authReply)
            if (authReply[1] != 0x00.toByte()) return -1

            // RFC 1928: CONNECT domain targetHost:targetPort
            val hBytes = targetHost.toByteArray(Charsets.US_ASCII)
            val connReq = ByteArray(7 + hBytes.size)
            connReq[0] = 0x05
            connReq[1] = 0x01 // CONNECT
            connReq[2] = 0x00
            connReq[3] = 0x03 // ATYP = DOMAINNAME
            connReq[4] = hBytes.size.toByte()
            System.arraycopy(hBytes, 0, connReq, 5, hBytes.size)
            connReq[5 + hBytes.size] = ((targetPort shr 8) and 0xFF).toByte()
            connReq[6 + hBytes.size] = (targetPort and 0xFF).toByte()

            val tWarmStart = System.nanoTime()
            rawOut.write(connReq)
            rawOut.flush()

            val connHead = ByteArray(4)
            dataIn.readFully(connHead)
            if (connHead[0] != 0x05.toByte() || connHead[1] != 0x00.toByte()) return -1
            val skipLen = when (connHead[3].toInt() and 0xFF) {
                0x01 -> 6
                0x03 -> (dataIn.readUnsignedByte()) + 2
                0x04 -> 18
                else -> return -1
            }
            if (skipLen > 0) {
                dataIn.readFully(ByteArray(skipLen))
            }

            val remAfterSocks = remainingMs()
            if (remAfterSocks < 250 || isCancelled()) return -1
            rawSock.soTimeout = remAfterSocks

            val ioIn: InputStream
            val ioOut = if (useTls) {
                val sslFactory = SSLSocketFactory.getDefault() as SSLSocketFactory
                val ssl = sslFactory.createSocket(rawSock, targetHost, targetPort, true) as SSLSocket
                ssl.soTimeout = remAfterSocks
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

            // Step 1: Warm-up validates full proxy tunnel + strict HTTP 204 (rejects captive portals/blocks).
            val req1 = "GET $path HTTP/1.1\r\n" +
                "Host: $targetHost\r\n" +
                "User-Agent: Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36\r\n" +
                "Connection: keep-alive\r\n\r\n"
            ioOut.write(req1.toByteArray(Charsets.US_ASCII))
            ioOut.flush()

            val resp1 = readHttpResponseMeta(ioIn)
            if (resp1.code != 204) return -1
            val warmMs = ((System.nanoTime() - tWarmStart) / 1_000_000L).toInt().coerceIn(1, 9999)

            val remStep2 = remainingMs()
            if (!resp1.canKeepAlive || isCancelled() || remStep2 < 300) {
                return warmMs
            }

            // Step 2: True unified delay — pure 1-RTT round-trip over the already-open tunnel!
            val req2 = "GET $path HTTP/1.1\r\n" +
                "Host: $targetHost\r\n" +
                "User-Agent: Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36\r\n" +
                "Connection: close\r\n\r\n"
            activeSock.soTimeout = minOf(remStep2, 2500).coerceAtLeast(350)
            val tRtt = System.nanoTime()
            ioOut.write(req2.toByteArray(Charsets.US_ASCII))
            ioOut.flush()

            val code2 = readHttpStatusOnly(ioIn)
            val rttMs = ((System.nanoTime() - tRtt) / 1_000_000L).toInt().coerceIn(1, 9999)
            return if (code2 == 204) rttMs else warmMs
        } catch (_: Throwable) {
            return -1
        } finally {
            try { activeSock?.close() } catch (_: Throwable) {}
            if (activeSock !== rawSock) {
                try { rawSock?.close() } catch (_: Throwable) {}
            }
        }
    }

    private data class HttpProbeMeta(val code: Int, val canKeepAlive: Boolean)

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

    private fun readHttpResponseMeta(input: InputStream): HttpProbeMeta {
        val code = parseHttpStatusCode(readAsciiLine(input))
        if (code < 0) return HttpProbeMeta(-1, false)
        var contentLength = 0
        var connectionClose = false
        var chunked = false
        while (true) {
            val line = readAsciiLine(input) ?: break
            if (line.isEmpty()) break
            if (line.startsWith("Content-Length:", ignoreCase = true)) {
                contentLength = line.substring(15).trim().toIntOrNull() ?: 0
            } else if (line.startsWith("Connection:", ignoreCase = true) &&
                line.contains("close", ignoreCase = true)
            ) {
                connectionClose = true
            } else if (line.startsWith("Transfer-Encoding:", ignoreCase = true) &&
                line.contains("chunked", ignoreCase = true)
            ) {
                chunked = true
            }
        }
        // RFC 9110: 204/304 responses MUST NOT include a message body.
        if (contentLength > 0 && code != 204 && code != 304) {
            var rem = minOf(contentLength, 8192)
            val buf = ByteArray(256)
            while (rem > 0) {
                val n = input.read(buf, 0, minOf(buf.size, rem))
                if (n <= 0) break
                rem -= n
            }
        }
        return HttpProbeMeta(code, !connectionClose && !chunked)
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
