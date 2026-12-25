package org.flozvpn.flozvpn_app

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Instant Firebase Cloud Messaging receiver (sub-second delivery even while locked/Doze).
 * Shares the exact notification channel and seen-ID deduplication with AnnouncementJobService
 * so FCM and fallback polling never duplicate notifications.
 *
 * Gracefully stays dormant until android/app/google-services.json is added at build time.
 */
class FlozFirebaseMessagingService : FirebaseMessagingService() {
    companion object {
        const val TOPIC_ALL = "flozvpn_all"
        private const val PREF = "floz_push_prefs"
        private const val KEY_SUB_OK = "fcm_sub_ok"

        fun isConfigured(context: Context): Boolean {
            return try {
                val resId = context.resources.getIdentifier(
                    "google_app_id",
                    "string",
                    context.packageName,
                )
                if (resId == 0) return false
                FirebaseApp.getApps(context).isNotEmpty() || FirebaseApp.initializeApp(context) != null
            } catch (_: Throwable) {
                false
            }
        }

        fun isTopicSubscribed(context: Context): Boolean =
            context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
                .getBoolean(KEY_SUB_OK, false)

        fun syncTopicSubscription(context: Context, enabled: Boolean, force: Boolean = false) {
            if (!isConfigured(context)) return
            val sp = context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
            if (enabled && !force && sp.getBoolean(KEY_SUB_OK, false)) return
            try {
                AnnouncementJobService.ensureChannel(context)
                val fm = FirebaseMessaging.getInstance()
                if (enabled) {
                    fm.subscribeToTopic(TOPIC_ALL).addOnCompleteListener { task ->
                        sp.edit().putBoolean(KEY_SUB_OK, task.isSuccessful).apply()
                    }
                } else {
                    fm.unsubscribeFromTopic(TOPIC_ALL).addOnCompleteListener {
                        sp.edit().putBoolean(KEY_SUB_OK, false).apply()
                    }
                }
            } catch (_: Throwable) {
            }
        }
    }

    override fun onNewToken(token: String) {
        super.onNewToken(token)
        syncTopicSubscription(this, AnnouncementJobService.isEnabled(this), force = true)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        super.onMessageReceived(message)
        if (!AnnouncementJobService.isEnabled(this)) return

        val data = message.data
        val body = (data["body"] ?: data["text"] ?: message.notification?.body ?: "").trim()
        val rawTitle = (data["title"] ?: message.notification?.title ?: "").trim()
        val title = rawTitle.ifEmpty { "Nori" }
        if (body.isEmpty()) return

        val id = (data["id"] ?: message.messageId ?: "fcm_${System.currentTimeMillis()}").trim()
        val sev = (data["severity"] ?: "info").trim().lowercase()

        AnnouncementJobService.markSeen(this, id)
        AnnouncementJobService.postNotification(this, id, title, body, sev)
    }
}
