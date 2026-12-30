package org.flozvpn.flozvpn_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.net.TrafficStats
import android.os.PowerManager
import android.os.SystemClock
import android.os.ParcelFileDescriptor
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.Chronometer
import android.widget.TextView
import java.io.BufferedReader
import java.io.File
import java.io.InputStreamReader
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.security.SecureRandom
import org.json.JSONArray
import org.json.JSONObject
import java.net.Socket
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Full native Android VPN service powered by embedded XTLS/Xray-core (libxray.so)
 * and hev-socks5-tunnel (libhev-socks5-tunnel.so).
 *
 * Keeps a thread-safe live tunnel snapshot so reopening or un-minimizing the app
 * always restores the exact VPN state and elapsed timer.
 */
class FlozVpnService : VpnService() {
    companion object {
        const val CHANNEL_ID = "nori_live_status_v1"
        const val NOTIF_ID = 7042
        const val ACTION_START = "org.flozvpn.flozvpn_app.VPN_START"
        const val ACTION_STOP = "org.flozvpn.flozvpn_app.VPN_STOP"
        const val ACTION_DISCONNECT_CLICK = "org.flozvpn.flozvpn_app.VPN_DISCONNECT_CLICK"
        const val ACTION_TOGGLE_ISLAND = "org.flozvpn.flozvpn_app.VPN_TOGGLE_ISLAND"
        const val ACTION_STATE_BROADCAST = "org.flozvpn.flozvpn_app.VPN_STATE"
        private const val PREF_NAME = "floz_vpn_live_snapshot"

        @Volatile
        var running: Boolean = false
        @Volatile
        var currentState: String = "disconnected"
        @Volatile
        var activeStartedAtMs: Long = 0L
        @Volatile
        var activeCountry: String = ""
        @Volatile
        var activeNodeName: String = ""
        @Volatile
        var activeNodeId: String = ""
        @Volatile
        var lastError: String? = null
        @Volatile
        var liveUpdateStatus: String = "idle"
        @Volatile
        var activeProxyHost: String = "127.0.0.1"
        @Volatile
        var activeHttpPort: Int = 0
        @Volatile
        var activeProxyUser: String = ""
        @Volatile
        var activeProxyPass: String = ""
        @Volatile
        var liveRxBps: Long = 0L
        @Volatile
        var liveTxBps: Long = 0L
        @Volatile
        var liveSessionRx: Long = 0L
        @Volatile
        var liveSessionTx: Long = 0L

        // In-memory-only last launch parameters for instant Quick Settings Tile / Always-On reconnect
        // (never written to plaintext storage).
        @Volatile private var cachedConfigJson: String = ""
        @Volatile private var cachedCountry: String = "ON"
        @Volatile private var cachedNodeName: String = "Nori"
        @Volatile private var cachedNodeId: String = ""
        @Volatile private var cachedSocksPort: Int = 10808
        @Volatile private var cachedMtu: Int = 1500
        @Volatile private var cachedIslandEnabled: Boolean = true
        @Volatile private var cachedTunMode: Boolean = true
        @Volatile private var cachedDisallowedApps: String = ""

        private val coreLogLock = Any()
        private val coreLogRing = ArrayDeque<String>(84)
        private val uuidScrubRegex = Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")

        fun appendCoreLog(line: String) {
            val clean = uuidScrubRegex.replace(line.trim(), "***-***").take(260)
            if (clean.isEmpty()) return
            synchronized(coreLogLock) {
                if (coreLogRing.size >= 80) coreLogRing.removeFirst()
                coreLogRing.addLast(clean)
            }
        }

        fun clearCoreLogs() {
            synchronized(coreLogLock) { coreLogRing.clear() }
        }

        fun getCoreLogs(): List<String> = synchronized(coreLogLock) { coreLogRing.toList() }

        fun quickRestartLast(context: Context): Boolean {
            val cfg = cachedConfigJson
            if (cfg.isBlank()) return false
            start(
                context = context,
                configJson = cfg,
                country = cachedCountry,
                nodeName = cachedNodeName,
                nodeId = cachedNodeId,
                socksPort = cachedSocksPort,
                mtu = cachedMtu,
                startedAtMs = System.currentTimeMillis(),
                islandEnabled = cachedIslandEnabled,
                tunMode = cachedTunMode,
                disallowedApps = cachedDisallowedApps,
            )
            return true
        }

        fun localProxyMap(): Map<String, Any> = mapOf(
            "running" to running,
            "host" to activeProxyHost,
            "httpPort" to activeHttpPort,
            "user" to activeProxyUser,
            "pass" to activeProxyPass,
        )

        fun trafficStatsMap(): Map<String, Any> = mapOf(
            "running" to running,
            "rxBps" to liveRxBps,
            "txBps" to liveTxBps,
            "totalRx" to liveSessionRx,
            "totalTx" to liveSessionTx,
        )

        fun canUseNativeLiveUpdates(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < 36) return false
            return try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                val res = nm.javaClass.getMethod("canPostPromotedNotifications").invoke(nm)
                res == true
            } catch (_: Throwable) {
                false
            }
        }

        fun snapshotMap(): Map<String, Any?> = mapOf(
            "running" to running,
            "state" to if (running) "connected" else currentState,
            "startedAtMs" to activeStartedAtMs,
            "country" to activeCountry,
            "nodeName" to activeNodeName,
            "nodeId" to activeNodeId,
            "error" to lastError,
        )

        private fun persistSnapshot(context: Context) {
            try {
                context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit()
                    .putBoolean("running", running)
                    .putString("state", currentState)
                    .putLong("startedAtMs", activeStartedAtMs)
                    .putString("country", activeCountry)
                    .putString("nodeName", activeNodeName)
                    .putString("nodeId", activeNodeId)
                    .putString("error", lastError)
                    .apply()
            } catch (_: Exception) {
            }
        }

        private fun clearSnapshot(context: Context) {
            try {
                context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit().clear().apply()
            } catch (_: Exception) {
            }
        }

        fun start(
            context: Context,
            configJson: String,
            country: String,
            nodeName: String,
            nodeId: String,
            socksPort: Int,
            mtu: Int,
            startedAtMs: Long,
            islandEnabled: Boolean,
            tunMode: Boolean = true,
            disallowedApps: String = "",
        ) {
            val intent = Intent(context, FlozVpnService::class.java).apply {
                action = ACTION_START
                putExtra("configJson", configJson)
                putExtra("country", country)
                putExtra("nodeName", nodeName)
                putExtra("nodeId", nodeId)
                putExtra("socksPort", socksPort)
                putExtra("mtu", mtu)
                putExtra("startedAtMs", startedAtMs)
                putExtra("islandEnabled", islandEnabled)
                putExtra("tunMode", tunMode)
                putExtra("disallowedApps", disallowedApps)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun setIslandEnabled(context: Context, enabled: Boolean) {
            val intent = Intent(context, FlozVpnService::class.java).apply {
                action = ACTION_TOGGLE_ISLAND
                putExtra("islandEnabled", enabled)
            }
            try {
                context.startService(intent)
            } catch (_: Exception) {
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, FlozVpnService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.startService(intent)
            } catch (_: Exception) {
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val stopping = AtomicBoolean(false)
    private val bootGeneration = java.util.concurrent.atomic.AtomicInteger(0)
    private var xrayProcess: Process? = null
    private var tunInterface: ParcelFileDescriptor? = null
    private var windowManager: WindowManager? = null
    private var islandView: View? = null
    private var islandCountryText: TextView? = null
    private var islandTimerView: Chronometer? = null
    private var lastSubtitle: String = ""
    private var timerRunning: Boolean = false
    private var sessionBaseRx: Long = -1L
    private var sessionBaseTx: Long = -1L
    private var lastRxBytes: Long = -1L
    private var lastTxBytes: Long = -1L
    private var lastSpeedTsMs: Long = 0L
    private var rxSpeedBps: Long = 0L
    private var txSpeedBps: Long = 0L

    private fun resetSpeedStats() {
        val uid = android.os.Process.myUid()
        val rx = TrafficStats.getUidRxBytes(uid)
        val tx = TrafficStats.getUidTxBytes(uid)
        sessionBaseRx = rx
        sessionBaseTx = tx
        lastRxBytes = rx
        lastTxBytes = tx
        lastSpeedTsMs = SystemClock.elapsedRealtime()
        rxSpeedBps = 0L
        txSpeedBps = 0L
        liveRxBps = 0L
        liveTxBps = 0L
        liveSessionRx = 0L
        liveSessionTx = 0L
    }

    private fun sampleSpeedStats() {
        val uid = android.os.Process.myUid()
        val now = SystemClock.elapsedRealtime()
        val rx = TrafficStats.getUidRxBytes(uid)
        val tx = TrafficStats.getUidTxBytes(uid)
        if (lastSpeedTsMs > 0L && lastRxBytes >= 0L && lastTxBytes >= 0L && rx >= 0L && tx >= 0L) {
            val dtMs = (now - lastSpeedTsMs).coerceAtLeast(250L)
            rxSpeedBps = ((rx - lastRxBytes).coerceAtLeast(0L) * 1000L) / dtMs
            txSpeedBps = ((tx - lastTxBytes).coerceAtLeast(0L) * 1000L) / dtMs
        }
        if (sessionBaseRx >= 0L && rx >= sessionBaseRx) {
            liveSessionRx = rx - sessionBaseRx
        }
        if (sessionBaseTx >= 0L && tx >= sessionBaseTx) {
            liveSessionTx = tx - sessionBaseTx
        }
        liveRxBps = rxSpeedBps
        liveTxBps = txSpeedBps
        lastRxBytes = rx
        lastTxBytes = tx
        lastSpeedTsMs = now
    }

    private fun formatSpeed(bps: Long): String {
        if (bps < 512L) return "0 КБ/с"
        val kb = bps / 1024.0
        if (kb < 1000.0) {
            val rounded = if (kb < 10.0) String.format("%.0f", kb.coerceAtLeast(1.0)) else String.format("%.0f", kb)
            return "$rounded КБ/с"
        }
        val mb = kb / 1024.0
        return if (mb < 10.0) {
            String.format("%.1f МБ/с", mb)
        } else {
            String.format("%.0f МБ/с", mb)
        }
    }
    private val islandTimerRunnable = object : Runnable {
        override fun run() {
            if (!timerRunning || !running) return
            sampleSpeedStats()
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            if (pm?.isInteractive != false && foregroundShown) {
                try {
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.notify(
                        NOTIF_ID,
                        buildNotification(currentCountry, lastSubtitle.ifBlank { currentNode }, currentStartedAt),
                    )
                } catch (_: Exception) {}
            }
            mainHandler.postDelayed(this, 1000L)
        }
    }

    private fun startIslandTimer() {
        if (timerRunning) return
        resetSpeedStats()
        timerRunning = true
        mainHandler.removeCallbacks(islandTimerRunnable)
        mainHandler.postDelayed(islandTimerRunnable, 1000L)
    }

    private fun stopIslandTimer() {
        timerRunning = false
        rxSpeedBps = 0L
        txSpeedBps = 0L
        lastSpeedTsMs = 0L
        mainHandler.removeCallbacks(islandTimerRunnable)
    }

    private fun formatElapsed(startedAtMs: Long): String {
        val totalSec = ((System.currentTimeMillis() - startedAtMs) / 1000L).coerceAtLeast(0L)
        val h = totalSec / 3600L
        val m = (totalSec % 3600L) / 60L
        val sec = totalSec % 60L
        return if (h > 0) {
            String.format("%d:%02d:%02d", h, m, sec)
        } else {
            String.format("%02d:%02d", m, sec)
        }
    }
    private var currentCountry: String = "ON"
    private var currentNode: String = "Nori"
    private var currentNodeId: String = ""
    private var currentStartedAt: Long = System.currentTimeMillis()
    private var islandEnabled: Boolean = true
    private var foregroundShown: Boolean = false
    private var lastConfigJson: String = ""
    private var lastSocksPort: Int = 10808
    private var lastMtu: Int = 1500
    private var lastTunMode: Boolean = true
    private var lastDisallowedApps: List<String> = emptyList()
    private var netCallback: ConnectivityManager.NetworkCallback? = null
    @Volatile
    private var lastUnderlyingNet: Network? = null
    private var networkSwitchReboot: Runnable? = null
    @Volatile
    private var lastXrayLog: String = ""
        @Volatile
    private var lastXrayError: String = ""
    @Volatile
    private var xrayCrashStreak: Int = 0
    @Volatile
    private var lastXrayBootAtMs: Long = 0L

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP, ACTION_DISCONNECT_CLICK -> {
                shutdownTunnel("disconnected", null)
                return START_NOT_STICKY
            }

            ACTION_TOGGLE_ISLAND -> {
                islandEnabled = intent.getBooleanExtra("islandEnabled", true)
                mainHandler.post {
                    if (running) {
                        showForeground(currentCountry, currentNode, currentStartedAt, currentNode)
                        if (islandEnabled) {
                            showOrUpdateIsland(currentCountry)
                        } else {
                            removeIsland()
                        }
                    } else {
                        removeIsland()
                    }
                }
                return START_STICKY
            }

            ACTION_START -> {
                stopping.set(false)
                xrayCrashStreak = 0
                currentCountry = intent.getStringExtra("country")?.takeIf { it.isNotBlank() } ?: "ON"
                currentNode = intent.getStringExtra("nodeName")?.takeIf { it.isNotBlank() } ?: "Nori"
                currentNodeId = intent.getStringExtra("nodeId").orEmpty()
                currentStartedAt = intent.getLongExtra("startedAtMs", System.currentTimeMillis())
                islandEnabled = intent.getBooleanExtra("islandEnabled", true)
                val configJson = intent.getStringExtra("configJson") ?: ""
                val socksPort = intent.getIntExtra("socksPort", 10808)
                val mtu = intent.getIntExtra("mtu", 1500)

                activeCountry = currentCountry
                activeNodeName = currentNode
                activeNodeId = currentNodeId
                activeStartedAtMs = currentStartedAt
                lastError = null
                currentState = "connecting"
                persistSnapshot(this)

                showForeground(currentCountry, currentNode, currentStartedAt, "Подключаемся...")
                emitState("connecting", null)

                val tunMode = intent.getBooleanExtra("tunMode", true)
                val disallowedRaw = intent.getStringExtra("disallowedApps").orEmpty()
                val disallowedApps = disallowedRaw
                    .split(',')
                    .map { it.trim() }
                    .filter { it.isNotEmpty() && it != packageName }
                    .distinct()

                lastConfigJson = configJson
                lastSocksPort = socksPort
                lastMtu = mtu
                lastTunMode = tunMode
                lastDisallowedApps = disallowedApps
                cachedConfigJson = configJson
                cachedCountry = currentCountry
                cachedNodeName = currentNode
                cachedNodeId = currentNodeId
                cachedSocksPort = socksPort
                cachedMtu = mtu
                cachedIslandEnabled = islandEnabled
                cachedTunMode = tunMode
                cachedDisallowedApps = disallowedRaw
                registerNetworkWatcher()

                val gen = bootGeneration.incrementAndGet()
                Thread {
                    bootTunnel(configJson, socksPort, mtu, tunMode, disallowedApps, gen)
                }.start()
            }

            null, SERVICE_INTERFACE -> {
                if (!running && cachedConfigJson.isNotBlank()) {
                    quickRestartLast(this)
                }
            }
        }
        return START_STICKY
    }

    /**
     * Go binaries on Android (libxray.so without cgo) have no /etc/resolv.conf, so Xray's
     * "localhost" DNS tries 127.0.0.1:53 and fails with ECONNREFUSED.
     * Replace "localhost" with the active physical network's real IPv4 DNS server (fallback 77.88.8.8)
     * and ensure that bootstrap DNS IP is routed via "direct" to prevent startup/handoff deadlocks.
     */
    private fun resolvePhysicalIpv4Dns(network: Network?): String {
        val fallback = "77.88.8.8"
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return fallback
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val targetNet = network ?: findBestPhysicalNetwork() ?: return fallback
            val lp = cm.getLinkProperties(targetNet) ?: return fallback
            val ipv4 = lp.dnsServers
                .filterIsInstance<Inet4Address>()
                .mapNotNull { it.hostAddress }
                .firstOrNull { ip ->
                    ip.isNotBlank() &&
                        !ip.startsWith("127.") &&
                        !ip.startsWith("198.18.") &&
                        !ip.startsWith("0.")
                }
            ipv4 ?: fallback
        } catch (_: Throwable) {
            fallback
        }
    }

    private data class HardenedRuntimeConfig(
        val configJson: String,
        val loopbackHost: String,
        val socksPort: Int,
        val httpPort: Int,
        val proxyUser: String,
        val proxyPass: String,
    )

    /**
     * Picks a random IPv4 address inside 127.2.1.2..127.254.254.254 (the kernel routes
     * all of 127.0.0.0/8 on lo) and verifies it can bind cleanly; falls back to 127.0.0.1.
     * Makes local SOCKS5/HTTP completely invisible to 127.0.0.1 port scanners!
     */
    private fun allocateStealthLoopbackHost(): String {
        val rnd = SecureRandom()
        for (attempt in 0 until 4) {
            val a = 2 + rnd.nextInt(252)
            val b = 1 + rnd.nextInt(253)
            val c = 2 + rnd.nextInt(252)
            val candidate = "127.$a.$b.$c"
            try {
                ServerSocket(0, 1, InetAddress.getByName(candidate)).use {
                    return candidate
                }
            } catch (_: Throwable) {
            }
        }
        return "127.0.0.1"
    }

    private fun allocateEphemeralLoopbackPort(host: String, fallback: Int): Int {
        return try {
            ServerSocket(0, 1, InetAddress.getByName(host)).use { it.localPort }
        } catch (_: Throwable) {
            fallback
        }
    }

    private fun randomSessionSecret(len: Int = 24): String {
        val alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
        val rnd = SecureRandom()
        val sb = StringBuilder(len)
        for (i in 0 until len) {
            sb.append(alphabet[rnd.nextInt(alphabet.length)])
        }
        return sb.toString()
    }

    /**
     * Hardens the runtime Xray config on Android against both Android DNS bugs and
     * third-party app localhost scanning (closing the Happ/v2ray open-10808/10085 leak):
     * 1) Replaces "localhost" DNS with physical IPv4 DNS + explicit direct route.
     * 2) Strips `api` / `api-in` (HandlerService on :10085) so no local app can query Xray.
     * 3) In TUN mode, binds SOCKS5 & HTTP inbounds to ephemeral random loopback ports with
     *    a fresh per-session 24-char password so :10808/:10809 stay closed and un-probed.
     */
    private fun prepareAndroidXrayConfig(
        rawJson: String,
        physicalNet: Network?,
        tunMode: Boolean,
        requestedSocksPort: Int,
    ): HardenedRuntimeConfig {
        val fallbackHttpPort = requestedSocksPort + 1
        return try {
            val bootstrapDns = resolvePhysicalIpv4Dns(physicalNet)
            val root = JSONObject(rawJson)

            // 1. Strip unauthenticated local Xray gRPC API (port 10085 / HandlerService).
            root.remove("api")

            val loopbackHost = if (tunMode) allocateStealthLoopbackHost() else "127.0.0.1"
            val effectiveSocksPort = if (tunMode) allocateEphemeralLoopbackPort(loopbackHost, requestedSocksPort) else requestedSocksPort
            var effectiveHttpPort = if (tunMode) allocateEphemeralLoopbackPort(loopbackHost, fallbackHttpPort) else fallbackHttpPort
            if (tunMode && effectiveHttpPort == effectiveSocksPort) {
                effectiveHttpPort = allocateEphemeralLoopbackPort(loopbackHost, fallbackHttpPort)
            }
            val proxyUser = if (tunMode) "nori" else ""
            val proxyPass = if (tunMode) randomSessionSecret(24) else ""

            // 2. Rewrite inbounds: drop api-in, harden socks-in & http-in on stealth loopback IP in TUN mode.
            val inbounds = root.optJSONArray("inbounds")
            if (inbounds != null) {
                val cleanInbounds = JSONArray()
                for (i in 0 until inbounds.length()) {
                    val ib = inbounds.optJSONObject(i) ?: continue
                    val tag = ib.optString("tag")
                    val proto = ib.optString("protocol").lowercase()
                    if (tag == "api-in" || proto == "dokodemo-door") continue
                    if (proto == "socks" || tag == "socks-in") {
                        ib.put("listen", loopbackHost)
                        ib.put("port", effectiveSocksPort)
                        val st = ib.optJSONObject("settings") ?: JSONObject().also { ib.put("settings", it) }
                        st.put("udp", true)
                        st.put("ip", loopbackHost)
                        if (tunMode) {
                            st.put("auth", "password")
                            st.put(
                                "accounts",
                                JSONArray().put(JSONObject().put("user", proxyUser).put("pass", proxyPass)),
                            )
                        }
                    } else if (proto == "http" || tag == "http-in") {
                        ib.put("listen", loopbackHost)
                        if (tunMode) {
                            ib.put("port", effectiveHttpPort)
                            val st = ib.optJSONObject("settings") ?: JSONObject().also { ib.put("settings", it) }
                            st.put(
                                "accounts",
                                JSONArray().put(JSONObject().put("user", proxyUser).put("pass", proxyPass)),
                            )
                        } else {
                            effectiveHttpPort = ib.optInt("port", fallbackHttpPort)
                        }
                    }
                    cleanInbounds.put(ib)
                }
                root.put("inbounds", cleanInbounds)
            }

            // 2b. Add Xray built-in dns-out outbound in TUN mode so DNS queries return real public IPv4s
            // (eliminating mapdns Fake-IP 240.0.0.x & 198.18.0.2 signatures completely!).
            if (tunMode) {
                val outbounds = root.optJSONArray("outbounds")
                if (outbounds != null) {
                    val hasDnsOut = (0 until outbounds.length()).any { idx ->
                        outbounds.optJSONObject(idx)?.optString("tag") == "dns-out"
                    }
                    if (!hasDnsOut) {
                        outbounds.put(JSONObject().put("tag", "dns-out").put("protocol", "dns"))
                    }
                }
            }

            // 3. Replace Android-broken "localhost" DNS with physical IPv4 DNS.
            var replacedAny = false
            val dns = root.optJSONObject("dns")
            val servers = dns?.optJSONArray("servers")
            if (servers != null) {
                for (i in 0 until servers.length()) {
                    val item = servers.opt(i)
                    if (item is String && item == "localhost") {
                        servers.put(i, bootstrapDns)
                        replacedAny = true
                    } else if (item is JSONObject && item.optString("address") == "localhost") {
                        item.put("address", bootstrapDns)
                        replacedAny = true
                    }
                }
            }

            // 4. Clean routing rules (remove api rule, ensure bootstrap DNS goes direct).
            val routing = root.optJSONObject("routing")
            val rules = routing?.optJSONArray("rules")
            if (rules != null) {
                val updatedRules = JSONArray()
                var hasDirectRule = false
                for (i in 0 until rules.length()) {
                    val r = rules.optJSONObject(i) ?: continue
                    if (r.optString("outboundTag") == "api") continue
                    if (r.optString("outboundTag") == "direct") {
                        val ips = r.optJSONArray("ip")
                        if (ips != null && (0 until ips.length()).any { j -> ips.optString(j) == bootstrapDns }) {
                            hasDirectRule = true
                        }
                    }
                    updatedRules.put(r)
                }
                val finalRules = JSONArray()
                if (tunMode) {
                    // Intercept TUN DNS (port 53 arriving on socks-in) with Xray's encrypted DoH dns-out
                    finalRules.put(
                        JSONObject().apply {
                            put("type", "field")
                            put("inboundTag", JSONArray().put("socks-in"))
                            put("network", "tcp,udp")
                            put("port", "53")
                            put("outboundTag", "dns-out")
                        },
                    )
                }
                if (replacedAny && !hasDirectRule) {
                    finalRules.put(
                        JSONObject().apply {
                            put("type", "field")
                            put("ip", JSONArray().put(bootstrapDns))
                            put("port", "53")
                            put("outboundTag", "direct")
                        },
                    )
                }
                for (i in 0 until updatedRules.length()) {
                    finalRules.put(updatedRules.opt(i))
                }
                routing.put("rules", finalRules)
            }

            HardenedRuntimeConfig(
                configJson = root.toString(),
                loopbackHost = loopbackHost,
                socksPort = effectiveSocksPort,
                httpPort = effectiveHttpPort,
                proxyUser = proxyUser,
                proxyPass = proxyPass,
            )
        } catch (_: Throwable) {
            HardenedRuntimeConfig(
                configJson = rawJson,
                loopbackHost = "127.0.0.1",
                socksPort = requestedSocksPort,
                httpPort = fallbackHttpPort,
                proxyUser = "",
                proxyPass = "",
            )
        }
    }

    private fun applyUnderlyingNetwork(network: Network?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) return
        try {
            if (network != null) {
                setUnderlyingNetworks(arrayOf(network))
            } else {
                setUnderlyingNetworks(null)
            }
        } catch (_: Throwable) {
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

    /**
     * Tracks true default-network transitions (Wi-Fi <-> LTE/5G, tower handoffs):
     * - Immediately calls `setUnderlyingNetworks` so Android routes upstream sockets
     *   over the fresh radio interface with accurate metered status.
     * - Rebinds Xray after a fast 450 ms debounce only when the actual physical default
     *   network changes (prevents stale sockets without false triggers on dual-radio standby).
     */
    private fun registerNetworkWatcher() {
        if (netCallback != null) return
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            lastUnderlyingNet = findBestPhysicalNetwork()
            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    val caps = try {
                        cm.getNetworkCapabilities(network)
                    } catch (_: Throwable) {
                        null
                    }
                    if (caps != null && !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)) {
                        return
                    }
                    val prev = lastUnderlyingNet
                    lastUnderlyingNet = network
                    applyUnderlyingNetwork(network)
                    if (prev != null && prev != network && running && !stopping.get() && lastConfigJson.isNotBlank()) {
                        networkSwitchReboot?.let { mainHandler.removeCallbacks(it) }
                        val task = Runnable {
                            if (running && !stopping.get() && lastConfigJson.isNotBlank()) {
                                val gen = bootGeneration.incrementAndGet()
                                Thread {
                                    bootTunnel(
                                        lastConfigJson,
                                        lastSocksPort,
                                        lastMtu,
                                        lastTunMode,
                                        lastDisallowedApps,
                                        gen,
                                    )
                                }.start()
                            }
                        }
                        networkSwitchReboot = task
                        mainHandler.postDelayed(task, 650L)
                    }
                }

                override fun onLost(network: Network) {
                    if (lastUnderlyingNet == network) {
                        val fallback = findBestPhysicalNetwork()
                        lastUnderlyingNet = fallback
                        applyUnderlyingNetwork(fallback)
                    }
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                cm.registerDefaultNetworkCallback(cb)
            } else {
                val req = NetworkRequest.Builder()
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    .build()
                cm.registerNetworkCallback(req, cb)
            }
            netCallback = cb
        } catch (_: Throwable) {
        }
    }

    private fun unregisterNetworkWatcher() {
        networkSwitchReboot?.let { mainHandler.removeCallbacks(it) }
        networkSwitchReboot = null
        val cb = netCallback ?: return
        netCallback = null
        lastUnderlyingNet = null
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            cm.unregisterNetworkCallback(cb)
        } catch (_: Throwable) {
        }
    }

    private fun bootTunnel(
        configJson: String,
        socksPort: Int,
        mtu: Int,
        tunMode: Boolean,
        disallowedApps: List<String>,
        gen: Int,
    ) {
        var startupConfig: File? = null
        try {
            stopInternalProcesses()
            if (stopping.get() || gen != bootGeneration.get()) return
            if (configJson.isBlank()) {
                shutdownTunnel("error", "Пустая конфигурация Xray")
                return
            }

            val xrayDir = File(filesDir, "xray").apply { mkdirs() }
            copyAssetIfMissing("xray/geoip.dat", File(xrayDir, "geoip.dat"))
            copyAssetIfMissing("xray/geosite.dat", File(xrayDir, "geosite.dat"))

            // The core reads the file only during startup. Avoid a persistent plaintext copy.
            File(xrayDir, "config.json").delete()
            val configFile = File.createTempFile("nori-start-", ".json", noBackupFilesDir)
            startupConfig = configFile
            val resolvedPhysicalNet = lastUnderlyingNet ?: findBestPhysicalNetwork()
            val hardened = prepareAndroidXrayConfig(configJson, resolvedPhysicalNet, tunMode, socksPort)
            configFile.writeText(hardened.configJson, Charsets.UTF_8)

            val xrayBin = File(applicationInfo.nativeLibraryDir, "libxray.so")
            if (!xrayBin.exists()) {
                shutdownTunnel("error", "Ядро Xray не найдено (нужен arm64-v8a)")
                return
            }
            if (!xrayBin.canExecute()) {
                xrayBin.setExecutable(true)
            }

            lastXrayLog = ""
            lastXrayError = ""
            val pb = ProcessBuilder(xrayBin.absolutePath, "run", "-c", configFile.absolutePath)
                .directory(xrayDir)
                .redirectErrorStream(true)
            pb.environment()["XRAY_LOCATION_ASSET"] = xrayDir.absolutePath
            // Go runtime mobile tuning: prevents burst RAM spikes & GC pauses on 4K/Speedtest
            pb.environment()["GOMEMLIMIT"] = "128MiB"
            pb.environment()["GOGC"] = "80"
            val proc = pb.start()
            xrayProcess = proc

            Thread {
                try {
                    BufferedReader(InputStreamReader(proc.inputStream)).use { br ->
                        var line: String?
                        while (br.readLine().also { line = it } != null) {
                            val trimmed = line?.trim().orEmpty()
                            if (trimmed.isNotEmpty()) {
                                lastXrayLog = trimmed
                                appendCoreLog(trimmed)
                                if (trimmed.contains("Failed to start", ignoreCase = true) ||
                                    trimmed.contains("[Error]", ignoreCase = true) ||
                                    trimmed.contains("failed to load", ignoreCase = true)
                                ) {
                                    lastXrayError = trimmed
                                }
                            }
                        }
                    }
                } catch (_: Exception) {
                }
                // Watchdog: if Xray crashes unexpectedly (OOM/panic) during an active session,
                // auto-recover instead of leaving a dead "zombie" TUN blackholing all traffic.
                val exitCode = try {
                    proc.waitFor()
                } catch (_: Throwable) {
                    -1
                }
                if (running && !stopping.get() && gen == bootGeneration.get() && xrayProcess === proc) {
                    val aliveMs = SystemClock.elapsedRealtime() - lastXrayBootAtMs
                    if (aliveMs > 60_000L) {
                        xrayCrashStreak = 0
                    }
                    val attempt = ++xrayCrashStreak
                    if (attempt <= 3 && lastConfigJson.isNotBlank()) {
                        val backoffMs = when (attempt) {
                            1 -> 600L
                            2 -> 1500L
                            else -> 3000L
                        }
                        mainHandler.postDelayed({
                            if (running && !stopping.get() && gen == bootGeneration.get()) {
                                val nextGen = bootGeneration.incrementAndGet()
                                Thread {
                                    bootTunnel(
                                        lastConfigJson,
                                        lastSocksPort,
                                        lastMtu,
                                        lastTunMode,
                                        lastDisallowedApps,
                                        nextGen,
                                    )
                                }.start()
                            }
                        }, backoffMs)
                    } else {
                        val reason = lastXrayError.ifEmpty { lastXrayLog }.ifEmpty { "Ядро Xray остановилось (код $exitCode)" }
                        shutdownTunnel("error", reason.take(400))
                    }
                }
            }.start()

            val ready = waitForPort(hardened.loopbackHost, hardened.socksPort, 5000)
            configFile.delete()
            if (!ready) {
                if (stopping.get() || gen != bootGeneration.get()) return
                val rawErr = lastXrayError.ifEmpty { lastXrayLog }
                val hint = if (rawErr.isNotEmpty()) {
                    rawErr.take(600)
                } else {
                    "Xray не открыл локальный порт ${hardened.socksPort}"
                }
                shutdownTunnel("error", hint)
                return
            }
            if (stopping.get() || gen != bootGeneration.get()) return

            if (tunMode) {
                // hev-socks5-tunnel official Android tuning:
                // - mtu 8500 minimizes packet overhead inside virtual TUN (real outer packets
                //   are segmented cleanly by the kernel TCP stack per active Wi-Fi/LTE interface).
                // - mapdns (198.18.0.2:53 -> 240.0.0.0/4) passes real domain names to Xray SOCKS5
                //   so DNS works reliably even when mobile carriers hijack UDP/53!
                val tunMtu = mtu.coerceIn(1280, 1500)
                val builder = Builder()
                    .setSession("Nori")
                    .setMtu(tunMtu)
                    .addAddress("10.14.0.1", 30)
                    .addRoute("0.0.0.0", 0)
                    .addDnsServer("1.1.1.1")
                    .addDnsServer("8.8.8.8")
                val physicalNet = lastUnderlyingNet ?: findBestPhysicalNetwork()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1 && physicalNet != null) {
                    try {
                        builder.setUnderlyingNetworks(arrayOf(physicalNet))
                    } catch (_: Throwable) {
                    }
                }
                try {
                    builder.addDisallowedApplication(packageName)
                } catch (_: Exception) {
                }
                // Per-app split tunneling (banks, Mir Pay, Gosuslugi, etc. bypass VPN completely)
                for (pkg in disallowedApps) {
                    try {
                        builder.addDisallowedApplication(pkg)
                    } catch (_: Exception) {
                    }
                }
                val tun = builder.establish()
                if (tun == null) {
                    shutdownTunnel("error", "Система не разрешила создать VPN-интерфейс")
                    return
                }
                tunInterface = tun
                if (physicalNet != null) {
                    applyUnderlyingNetwork(physicalNet)
                }

                val tproxyFile = File(xrayDir, "tproxy.yml")
                val authLines = if (hardened.proxyPass.isNotEmpty()) {
                    "  username: '${hardened.proxyUser}'\n  password: '${hardened.proxyPass}'\n"
                } else {
                    ""
                }
                tproxyFile.writeText(
                    "tunnel:\n" +
                        "  mtu: $tunMtu\n" +
                        "  ipv4: 10.14.0.1\n" +
                        "socks5:\n" +
                        "  port: ${hardened.socksPort}\n" +
                        "  address: ${hardened.loopbackHost}\n" +
                        "  udp: 'udp'\n" +
                        authLines +
                        "misc:\n" +
                        "  task-stack-size: 86016\n" +
                        "  tcp-buffer-size: 131072\n" +
                        "  udp-recv-buffer-size: 524288\n" +
                        "  udp-copy-buffer-nums: 16\n" +
                        "  max-session-count: 1024\n" +
                        "  connect-timeout: 5000\n" +
                        "  tcp-read-write-timeout: 180000\n" +
                        "  udp-read-write-timeout: 45000\n" +
                        "  log-level: error\n",
                    Charsets.UTF_8,
                )

                val started = try {
                    TProxyService.TProxyStartService(tproxyFile.absolutePath, tun.fd)
                } catch (t: Throwable) {
                    shutdownTunnel("error", "Ошибка запуска туннеля: ${t.javaClass.simpleName}: ${t.message}")
                    return
                }
                if (!started) {
                    shutdownTunnel("error", "hev-socks5-tunnel не запустился")
                    return
                }
            }

            lastXrayBootAtMs = SystemClock.elapsedRealtime()
            activeProxyHost = hardened.loopbackHost
            activeHttpPort = hardened.httpPort
            activeProxyUser = hardened.proxyUser
            activeProxyPass = hardened.proxyPass
            running = true
            currentState = "connected"
            activeStartedAtMs = currentStartedAt
            activeCountry = currentCountry
            activeNodeName = currentNode
            activeNodeId = currentNodeId
            lastError = null
            persistSnapshot(this)

            val notifSub = if (tunMode) currentNode else "Прокси-режим (:$socksPort)"
            mainHandler.post {
                if (stopping.get() || gen != bootGeneration.get()) return@post
                showForeground(currentCountry, currentNode, currentStartedAt, notifSub)
                if (islandEnabled) {
                    showOrUpdateIsland(currentCountry)
                }
            }
            emitState("connected", null)
        } catch (t: Throwable) {
            shutdownTunnel("error", t.message ?: "Ошибка запуска VPN")
        } finally {
            startupConfig?.delete()
        }
    }

    private fun copyAssetIfMissing(assetPath: String, dest: File) {
        if (dest.exists() && dest.length() > 100_000L) return
        assets.open(assetPath).use { input ->
            dest.outputStream().use { output ->
                input.copyTo(output)
            }
        }
    }

    private fun waitForPort(host: String, port: Int, timeoutMs: Int): Boolean {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline && !stopping.get()) {
            try {
                Socket().use { s ->
                    s.connect(InetSocketAddress(host, port), 100)
                    return true
                }
            } catch (_: Exception) {
                try {
                    Thread.sleep(40)
                } catch (_: InterruptedException) {
                    return false
                }
            }
        }
        return false
    }

    private fun stopInternalProcesses() {
        activeProxyHost = "127.0.0.1"
        activeHttpPort = 0
        activeProxyUser = ""
        activeProxyPass = ""
        liveRxBps = 0L
        liveTxBps = 0L
        liveSessionRx = 0L
        liveSessionTx = 0L
        try {
            if (TProxyService.TProxyIsRunning()) {
                TProxyService.TProxyStopService()
            }
        } catch (_: Throwable) {
        }
        try {
            File(filesDir, "xray/tproxy.yml").delete()
        } catch (_: Throwable) {
        }
        try {
            tunInterface?.close()
        } catch (_: Exception) {
        }
        tunInterface = null
        val proc = xrayProcess
        xrayProcess = null
        if (proc != null) {
            try {
                proc.destroy()
                // Wait briefly so the old xray releases ports 10808/10809/10085 before restarting
                // (compatible with Android 7.0+ / API 24 without relying on API 26 waitFor timeout).
                val deadline = System.currentTimeMillis() + 650L
                while (System.currentTimeMillis() < deadline) {
                    try {
                        proc.exitValue()
                        break
                    } catch (_: IllegalThreadStateException) {
                        Thread.sleep(30)
                    }
                }
                try {
                    proc.exitValue()
                } catch (_: IllegalThreadStateException) {
                    if (Build.VERSION.SDK_INT >= 26) {
                        proc.destroyForcibly()
                    } else {
                        proc.destroy()
                    }
                    Thread.sleep(100)
                }
            } catch (_: Exception) {
            }
        }
    }

    private fun shutdownTunnel(state: String, errorMsg: String?) {
        bootGeneration.incrementAndGet()
        stopping.set(true)
        unregisterNetworkWatcher()
        running = false
        currentState = state
        activeStartedAtMs = 0L
        lastError = errorMsg
        if (state == "disconnected") {
            clearSnapshot(this)
        } else {
            persistSnapshot(this)
        }
        stopInternalProcesses()
        mainHandler.post {
            removeIsland()
            stopForegroundCompat()
            stopSelf()
        }
        emitState(state, errorMsg)
    }

    private fun emitState(state: String, errorMsg: String?) {
        val intent = Intent(ACTION_STATE_BROADCAST).apply {
            setPackage(packageName)
            putExtra("state", state)
            putExtra("startedAtMs", activeStartedAtMs)
            putExtra("country", activeCountry)
            putExtra("nodeName", activeNodeName)
            putExtra("nodeId", activeNodeId)
            if (errorMsg != null) putExtra("error", errorMsg)
        }
        sendBroadcast(intent)
        NoriTileService.requestSync(this)
    }

    override fun onRevoke() {
        shutdownTunnel("disconnected", null)
        super.onRevoke()
    }

    override fun onDestroy() {
        stopIslandTimer()
        unregisterNetworkWatcher()
        running = false
        currentState = "disconnected"
        activeStartedAtMs = 0L
        clearSnapshot(this)
        stopInternalProcesses()
        removeIsland()
        super.onDestroy()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            // Remove legacy low-importance channel if present
            try { nm.deleteNotificationChannel("flozvpn_live_status") } catch (_: Exception) {}
            try { nm.deleteNotificationChannel("flozvpn_live_status_v2") } catch (_: Exception) {}
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                // Silent IMPORTANCE_DEFAULT satisfies both stock Android 16 Live Updates & OriginOS 6 Origin Island
                val ch = NotificationChannel(
                    CHANNEL_ID,
                    "Статус подключения",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Живой значок Nori со страной в строке состояния"
                    setShowBadge(false)
                    enableVibration(false)
                    enableLights(false)
                    setSound(null, null)
                }
                nm.createNotificationChannel(ch)
            }
        }
    }

    private fun showForeground(
        country: String,
        nodeName: String,
        startedAtMs: Long,
        subtitle: String,
    ) {
        lastSubtitle = subtitle.ifBlank { nodeName }
        currentStartedAt = startedAtMs
        val notif = buildNotification(country, lastSubtitle, startedAtMs)
        if (!lastSubtitle.startsWith("Подключаемся")) {
            startIslandTimer()
        }
        if (!foregroundShown) {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(
                    NOTIF_ID,
                    notif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIF_ID, notif)
            }
            foregroundShown = true
        } else {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(NOTIF_ID, notif)
        }
    }

    private fun stopForegroundCompat() {
        stopIslandTimer()
        foregroundShown = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    private fun countryFlagEmoji(raw: String): String {
        val code = raw.trim().uppercase()
        if (code.length != 2 || code[0] !in 'A'..'Z' || code[1] !in 'A'..'Z') return "🛡"
        val first = 0x1F1E6 + (code[0] - 'A')
        val second = 0x1F1E6 + (code[1] - 'A')
        return String(Character.toChars(first)) + String(Character.toChars(second))
    }

    private fun stripLeadingFlags(raw: String): String {
        var i = 0
        val len = raw.length
        while (i < len) {
            val cp = raw.codePointAt(i)
            val charCount = Character.charCount(cp)
            val isFlag = cp in 0x1F1E6..0x1F1FF || cp == 0xFE0F || cp == 0x200D
            val isSep = cp == ' '.code || cp == '\t'.code || cp == '·'.code ||
                cp == '-'.code || cp == '–'.code || cp == '—'.code || cp == '|'.code || cp == '•'.code
            if (isFlag || isSep) {
                i += charCount
            } else {
                break
            }
        }
        return raw.substring(i).trim()
    }

    private fun makeCountryBadge(code: String): Bitmap {
        val size = 128
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val rect = RectF(4f, 4f, size - 4f, size - 4f)
        val bg = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f, 0f, size.toFloat(), size.toFloat(),
                Color.parseColor("#102C4A"),
                Color.parseColor("#071220"),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRoundRect(rect, 34f, 34f, bg)
        val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 3.5f
            shader = LinearGradient(
                0f, 0f, size.toFloat(), size.toFloat(),
                Color.parseColor("#997DD3FC"),
                Color.parseColor("#4438BDF8"),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRoundRect(rect, 34f, 34f, rim)
        val label = code.trim().uppercase().take(3).ifEmpty { "ON" }
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#E8F6FF")
            textSize = if (label.length >= 3) 40f else 48f
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        val fm = textPaint.fontMetrics
        val cy = size / 2f - (fm.ascent + fm.descent) / 2f
        canvas.drawText(label, size / 2f, cy, textPaint)
        return bmp
    }

    private fun buildNotification(
        country: String,
        subtitle: String,
        startedAtMs: Long,
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPi = PendingIntent.getActivity(
            this,
            20,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val discIntent = Intent(this, FlozVpnService::class.java).apply {
            action = ACTION_DISCONNECT_CLICK
        }
        val discPi = PendingIntent.getService(
            this,
            21,
            discIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val shortTag = country.trim().uppercase().take(6).ifEmpty { "ON" }
        val flag = countryFlagEmoji(shortTag)
        val isConnecting = subtitle.startsWith("Подключаемся")
        val cleanNodeRaw = stripLeadingFlags(subtitle)
            .replace(Regex("^#_\\S+\\s*"), "")
            .trim()
        val cleanNode = stripLeadingFlags(cleanNodeRaw).ifBlank { "Защита активна" }
        val speedLine = "↓ ${formatSpeed(rxSpeedBps)}  ·  ↑ ${formatSpeed(txSpeedBps)}"
        // Keep header title short so it never collides with the chronometer (03:49) on OriginOS / OneUI.
        val titleText = if (shortTag.length == 2) "$flag $shortTag · Nori" else "Nori"
        val collapsedText = if (isConnecting) "Устанавливаем защищённый туннель" else "$cleanNode · $speedLine"
        val expandedText = if (isConnecting) "Устанавливаем защищённый туннель" else "$cleanNode\n$speedLine"

        builder
            .setSmallIcon(R.drawable.ic_stat_floz)
            .setLargeIcon(makeCountryBadge(shortTag))
            .setColor(Color.parseColor("#38BDF8"))
            .setContentTitle(titleText)
            .setContentText(collapsedText)
            .setStyle(Notification.BigTextStyle().bigText(expandedText))
            .setSubText(shortTag)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setWhen(startedAtMs)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setContentIntent(openPi)
            .setCategory(Notification.CATEGORY_STATUS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(Notification.Action.Builder(null, "Отключить", discPi).build())

        // Android 16+ (API 36+) Official Live Updates — renders native status bar / island capsule
        // universally across OEMs with ZERO overlay permission!
        if (Build.VERSION.SDK_INT >= 36 && islandEnabled) {
            val chipLabel = if (isConnecting) "•••" else formatElapsed(startedAtMs)
            try {
                builder.javaClass
                    .getMethod("setRequestPromotedOngoing", Boolean::class.javaPrimitiveType)
                    .invoke(builder, true)
            } catch (_: Exception) {
            }
            try {
                builder.javaClass
                    .getMethod("setShortCriticalText", CharSequence::class.java)
                    .invoke(builder, chipLabel)
            } catch (_: Exception) {
            }
            try {
                val extras = android.os.Bundle().apply {
                    putBoolean("android.requestPromotedOngoing", true)
                    putCharSequence("android.shortCriticalText", chipLabel)
                }
                builder.addExtras(extras)
            } catch (_: Exception) {
            }
        }
        val built = builder.build()
        if (Build.VERSION.SDK_INT >= 36) {
            val canPost = canUseNativeLiveUpdates(this)
            val hasChar = try {
                built.javaClass.getMethod("hasPromotableCharacteristics").invoke(built) == true
            } catch (_: Throwable) {
                false
            }
            liveUpdateStatus = "canPost=$canPost,char=$hasChar"
        } else {
            liveUpdateStatus = "api_${Build.VERSION.SDK_INT}"
        }
        return built
    }

    private fun dp(value: Float): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value,
            resources.displayMetrics,
        ).toInt()

    private fun showOrUpdateIsland(country: String) {
        // On Android 16+ with native Live Updates active, the system renders the status bar capsule
        // with ZERO extra permissions — skip floating overlay to avoid duplicates.
        if (canUseNativeLiveUpdates(this)) {
            removeIsland()
            return
        }
        // On older Android versions, draw the cutout pill silently ONLY if overlay was already granted.
        // Never pop permission prompts or nagging warnings.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            return
        }
        if (islandView != null) {
            islandCountryText?.text = country
            islandTimerView?.base = SystemClock.elapsedRealtime() - (System.currentTimeMillis() - currentStartedAt).coerceAtLeast(0L)
            return
        }

        var targetY = dp(6f)
        var spacerW = dp(52f)
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val cutout = windowManager?.currentWindowMetrics?.windowInsets?.displayCutout
                val rect = cutout?.boundingRects?.firstOrNull()
                if (rect != null && rect.height() > 0) {
                    val pillH = dp(30f)
                    targetY = (rect.centerY() - pillH / 2).coerceAtLeast(dp(2f))
                    spacerW = (rect.width() + dp(22f)).coerceIn(dp(42f), dp(86f))
                }
            } catch (_: Exception) {
            }
        }

        val pill = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(11f), dp(4f), dp(12f), dp(4f))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(99f).toFloat()
                setColor(Color.parseColor("#FA000000"))
                setStroke(dp(0.8f).coerceAtLeast(1), Color.parseColor("#2EFFFFFF"))
            }
            elevation = dp(8f).toFloat()
            alpha = 1f
            scaleX = 0.86f
            scaleY = 0.86f
            setOnClickListener {
                val openIntent = Intent(this@FlozVpnService, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                }
                startActivity(openIntent)
            }
        }

        val icon = ImageView(this).apply {
            setImageResource(R.drawable.ic_stat_floz)
            setColorFilter(Color.parseColor("#7DD3FC"))
            scaleType = ImageView.ScaleType.FIT_CENTER
            layoutParams = LinearLayout.LayoutParams(dp(15f), dp(15f))
        }
        val cameraSpacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(spacerW, 1)
        }
        val label = TextView(this).apply {
            text = country
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            includeFontPadding = false
        }
        val sep = TextView(this).apply {
            text = " · "
            setTextColor(Color.parseColor("#6694A3B8"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            includeFontPadding = false
        }
        val timer = Chronometer(this).apply {
            base = SystemClock.elapsedRealtime() - (System.currentTimeMillis() - currentStartedAt).coerceAtLeast(0L)
            setTextColor(Color.parseColor("#DCF2FF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            fontFeatureSettings = "tnum"
            includeFontPadding = false
            start()
        }
        islandCountryText = label
        islandTimerView = timer

        pill.addView(icon)
        pill.addView(cameraSpacer)
        pill.addView(label)
        pill.addView(sep)
        pill.addView(timer)

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            dp(30f),
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = targetY
            if (Build.VERSION.SDK_INT >= 30) {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            } else if (Build.VERSION.SDK_INT >= 28) {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }

        try {
            windowManager?.addView(pill, params)
            islandView = pill
            pill.animate().scaleX(1f).scaleY(1f).setDuration(220).start()
        } catch (t: Throwable) {
            islandView = null
            android.util.Log.e("FlozIsland", "Failed to add island overlay", t)
            emitState("island_warn", "Не удалось показать остров: ${t.javaClass.simpleName}")
        }
    }

    private fun removeIsland() {
        val v = islandView ?: return
        islandView = null
        islandCountryText = null
        try {
            v.animate()
                .alpha(0f)
                .scaleX(0.75f)
                .scaleY(0.75f)
                .setDuration(160)
                .withEndAction {
                    try {
                        windowManager?.removeView(v)
                    } catch (_: Exception) {
                    }
                }
                .start()
        } catch (_: Exception) {
            try {
                windowManager?.removeView(v)
            } catch (_: Exception) {
            }
        }
    }
}
