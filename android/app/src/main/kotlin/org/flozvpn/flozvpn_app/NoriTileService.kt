package org.flozvpn.flozvpn_app

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import androidx.annotation.RequiresApi

/**
 * Native Android Quick Settings Tile ("Nori") in the notification shade.
 * - One tap disconnects instantly without opening the app.
 * - One tap reconnects using cached session config in memory when permitted,
 *   or launches MainActivity with ACTION_QUICK_CONNECT for seamless auto-connect.
 */
@RequiresApi(Build.VERSION_CODES.N)
class NoriTileService : TileService() {
    companion object {
        const val ACTION_QUICK_CONNECT = "org.flozvpn.flozvpn_app.ACTION_QUICK_CONNECT"

        fun requestSync(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
            try {
                requestListeningState(
                    context.applicationContext,
                    ComponentName(context.applicationContext, NoriTileService::class.java),
                )
            } catch (_: Throwable) {
            }
        }
    }

    override fun onStartListening() {
        super.onStartListening()
        syncTileUi()
    }

    override fun onTileAdded() {
        super.onTileAdded()
        syncTileUi()
    }

    override fun onClick() {
        super.onClick()
        if (FlozVpnService.running || FlozVpnService.currentState == "connecting") {
            FlozVpnService.stop(this)
            syncTileUi()
            return
        }

        // Fast-path: if VPN permission is already granted and last session config is cached in RAM,
        // reconnect immediately right from the shade without launching an Activity.
        if (VpnService.prepare(this) == null && FlozVpnService.quickRestartLast(this)) {
            syncTileUi()
            return
        }

        // Cold start or VPN permission needed: open Nori and trigger auto-connect.
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            action = ACTION_QUICK_CONNECT
            putExtra("quickConnect", true)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                val pi = PendingIntent.getActivity(
                    this,
                    2401,
                    launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                startActivityAndCollapse(pi)
            } else {
                @Suppress("DEPRECATION")
                startActivityAndCollapse(launchIntent)
            }
        } catch (_: Throwable) {
            try {
                startActivity(launchIntent)
            } catch (_: Throwable) {
            }
        }
    }

    private fun syncTileUi() {
        val tile = qsTile ?: return
        val isOn = FlozVpnService.running
        val isConnecting = FlozVpnService.currentState == "connecting"
        tile.label = "Nori"
        tile.state = when {
            isOn -> Tile.STATE_ACTIVE
            isConnecting -> Tile.STATE_INACTIVE
            else -> Tile.STATE_INACTIVE
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = when {
                isOn -> {
                    val country = FlozVpnService.activeCountry.trim()
                    val node = FlozVpnService.activeNodeName.trim()
                    when {
                        node.isNotEmpty() -> node
                        country.isNotEmpty() -> country
                        else -> "Подключено"
                    }
                }
                isConnecting -> "Подключение..."
                else -> "Отключено"
            }
        }
        try {
            tile.updateTile()
        } catch (_: Throwable) {
        }
    }
}
