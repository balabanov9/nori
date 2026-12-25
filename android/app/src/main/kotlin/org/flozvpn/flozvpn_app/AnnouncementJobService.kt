package org.flozvpn.flozvpn_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.URL

/**
 * Self-hosted push/maintenance notification poller (zero Firebase / Play Services dependency).
 * Runs every 15 minutes via Android JobScheduler, persists across reboots, routes proxy-first
 * through 127.0.0.1:10809 when FlozVPN is active, and posts IMPORTANCE_HIGH heads-up alerts.
 */
class AnnouncementJobService : JobService() {
    companion object {
        private const val JOB_ID = 7081
        private const val CHANNEL_ID = "flozvpn_announcements"
        private const val PREF = "floz_push_prefs"
        private const val KEY_ENABLED = "push_enabled"
        private const val KEY_SEEN = "seen_ids"
        private const val ENDPOINT = "https://updates.edgegrid.online/api/announcements"

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
                .getBoolean(KEY_ENABLED, true)

        fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_ENABLED, enabled).apply()
            if (enabled) schedule(context) else cancel(context)
            FlozFirebaseMessagingService.syncTopicSubscription(context, enabled)
        }

        fun markSeen(context: Context, id: String) {
            if (id.isBlank()) return
            val sp = context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
            val next = (sp.getStringSet(KEY_SEEN, emptySet()) ?: emptySet()).toMutableSet()
            next.add(id)
            // Keep bounded set size
            val trimmed = if (next.size > 60) next.toList().takeLast(60).toSet() else next
            sp.edit().putStringSet(KEY_SEEN, trimmed).apply()
        }

        fun schedule(context: Context) {
            if (!isEnabled(context)) return
            try {
                val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
                    ?: return
                val existing = js.allPendingJobs.any { it.id == JOB_ID }
                if (existing) return
                val info = JobInfo.Builder(
                    JOB_ID,
                    ComponentName(context, AnnouncementJobService::class.java),
                )
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .setPeriodic(15L * 60L * 1000L)
                    .build()
                js.schedule(info)
            } catch (_: Throwable) {
            }
        }

        fun cancel(context: Context) {
            try {
                val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
                    ?: return
                js.cancel(JOB_ID)
            } catch (_: Throwable) {
            }
        }

        fun checkNowAsync(context: Context, onDone: (() -> Unit)? = null) {
            val appCtx = context.applicationContext
            Thread {
                try {
                    if (!isEnabled(appCtx)) return@Thread
                    val raw = fetchAnnouncements() ?: return@Thread
                    val root = JSONObject(raw)
                    val arr = root.optJSONArray("announcements") ?: return@Thread
                    val sp = appCtx.getSharedPreferences(PREF, Context.MODE_PRIVATE)
                    val seen = (sp.getStringSet(KEY_SEEN, emptySet()) ?: emptySet()).toMutableSet()
                    var changed = false
                    for (i in 0 until arr.length()) {
                        val obj = arr.optJSONObject(i) ?: continue
                        val id = obj.optString("id").trim()
                        val title = obj.optString("title").trim()
                        val body = obj.optString("body").trim()
                        val sev = obj.optString("severity", "info").trim().lowercase()
                        if (id.isEmpty() || title.isEmpty() || body.isEmpty()) continue
                        if (seen.contains(id)) continue
                        seen.add(id)
                        changed = true
                        postNotification(appCtx, id, title, body, sev)
                    }
                    if (changed) {
                        val trimmed = if (seen.size > 60) seen.toList().takeLast(60).toSet() else seen
                        sp.edit().putStringSet(KEY_SEEN, trimmed).apply()
                    }
                } catch (_: Throwable) {
                } finally {
                    onDone?.invoke()
                }
            }.start()
        }

        private fun fetchAnnouncements(): String? {
            val attempts = if (FlozVpnService.running) listOf(true, false) else listOf(false)
            for (useProxy in attempts) {
                var conn: HttpURLConnection? = null
                try {
                    val url = URL(ENDPOINT)
                    conn = if (useProxy) {
                        val proxy = Proxy(Proxy.Type.HTTP, InetSocketAddress("127.0.0.1", 10809))
                        url.openConnection(proxy) as HttpURLConnection
                    } else {
                        url.openConnection() as HttpURLConnection
                    }
                    conn.connectTimeout = 7000
                    conn.readTimeout = 7000
                    conn.requestMethod = "GET"
                    conn.setRequestProperty("User-Agent", "FlozVPN-Push/1.0")
                    conn.setRequestProperty("Cache-Control", "no-cache")
                    if (conn.responseCode in 200..299) {
                        BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use { br ->
                            return br.readText()
                        }
                    }
                } catch (_: Throwable) {
                } finally {
                    try { conn?.disconnect() } catch (_: Throwable) {}
                }
            }
            return null
        }

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                    val ch = NotificationChannel(
                        CHANNEL_ID,
                        "Новости и техработы",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Уведомления о технических работах и важных обновлениях FlozVPN"
                        setShowBadge(true)
                        enableVibration(true)
                    }
                    nm.createNotificationChannel(ch)
                }
            }
        }

        fun postNotification(
            context: Context,
            id: String,
            title: String,
            body: String,
            severity: String,
        ) {
            ensureChannel(context)
            val accent = when (severity) {
                "critical" -> Color.parseColor("#FF6B72")
                "warn" -> Color.parseColor("#F5B84B")
                else -> Color.parseColor("#38BDF8")
            }
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pi = PendingIntent.getActivity(
                context,
                id.hashCode(),
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            builder
                .setSmallIcon(R.drawable.ic_stat_floz)
                .setColor(accent)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(pi)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(7100 + (id.hashCode() and 0x0FFF), builder.build())
        }
    }

    override fun onStartJob(params: JobParameters?): Boolean {
        if (!isEnabled(this)) {
            jobFinished(params, false)
            return false
        }
        checkNowAsync(this) {
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}
