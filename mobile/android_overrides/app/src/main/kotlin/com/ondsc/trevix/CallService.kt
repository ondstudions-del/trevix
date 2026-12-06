package com.ondsc.trevix

import android.app.Notification
import android.app.PendingIntent
import android.app.Person
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder

/**
 * Llamada en curso: servicio en primer plano (micrófono) con un aviso fijo «Llamada en curso» (Colgar / volver a la
 * llamada). Así el audio no se corta al minimizar TREVIX y se puede usar el teléfono mientras se habla.
 */
class CallService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_STOP) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        val sid = intent.getStringExtra(EXTRA_SID).orEmpty()
        val name = intent.getStringExtra(EXTRA_NAME).orEmpty().ifEmpty { "TREVIX" }
        val avatarUrl = intent.getStringExtra(EXTRA_AVATAR).orEmpty()
        val startedAt = intent.getLongExtra(EXTRA_STARTED, System.currentTimeMillis())
        if (sid.isEmpty()) {
            stopSelf()
            return START_NOT_STICKY
        }
        val first = build(this, sid, name, startedAt, Push.avatarCached(avatarUrl))
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIF_ID, first, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            } else {
                startForeground(NOTIF_ID, first)
            }
        } catch (_: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (avatarUrl.isNotEmpty() && Push.avatarCached(avatarUrl) == null) {
            Thread {
                val bmp = Push.avatar(avatarUrl) ?: return@Thread
                getSystemService(android.app.NotificationManager::class.java)
                    .notify(NOTIF_ID, build(this, sid, name, startedAt, bmp))
            }.start()
        }
        return START_NOT_STICKY
    }

    companion object {
        const val ACTION_STOP = "com.ondsc.trevix.CALL_SERVICE_STOP"
        const val EXTRA_SID = "sid"
        const val EXTRA_NAME = "name"
        const val EXTRA_AVATAR = "avatar"
        const val EXTRA_STARTED = "started"
        const val NOTIF_ID = 7100

        fun start(c: Context, sid: String, name: String, avatar: String, startedAt: Long) {
            val i = Intent(c, CallService::class.java)
                .putExtra(EXTRA_SID, sid)
                .putExtra(EXTRA_NAME, name)
                .putExtra(EXTRA_AVATAR, avatar)
                .putExtra(EXTRA_STARTED, startedAt)
            if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i) else c.startService(i)
        }

        fun stop(c: Context) {
            c.stopService(Intent(c, CallService::class.java))
        }

        private fun build(c: Context, sid: String, name: String, startedAt: Long, avatar: Bitmap?): Notification {
            Push.ensureChannels(c)
            val openIntent = Intent(c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            val openPi = PendingIntent.getActivity(
                c, sid.hashCode() + 31, openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val hangPi = PendingIntent.getBroadcast(
                c,
                sid.hashCode() + 37,
                Intent(c, LiveKitCallReceiver::class.java)
                    .setAction(LiveKitCallReceiver.ACTION_HANGUP)
                    .putExtra(LiveKitCallReceiver.EXTRA_SESSION, sid),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val b = Push.builder(c, Push.CHANNEL_CALL_ONGOING)
                .setContentTitle(name)
                .setContentText("Llamada en curso")
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_CALL)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setWhen(startedAt)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setContentIntent(openPi)
            if (avatar != null) b.setLargeIcon(avatar)
            if (Build.VERSION.SDK_INT >= 31) {
                val person = Person.Builder().setName(name).setImportant(true)
                    .apply { if (avatar != null) setIcon(Icon.createWithBitmap(avatar)) }
                    .build()
                b.setStyle(Notification.CallStyle.forOngoingCall(person, hangPi))
                b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            } else {
                b.addAction(Notification.Action.Builder(null, "Colgar", hangPi).build())
            }
            return b.build()
        }
    }
}
