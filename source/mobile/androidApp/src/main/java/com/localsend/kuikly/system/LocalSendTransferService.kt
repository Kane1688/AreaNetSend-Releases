package com.localsend.kuikly.system

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.localsend.kuikly.KuiklyRenderActivity
import org.json.JSONObject

/** Foreground lifetime and wake lock for shared-owned active transfers. Text comes from shared. */
class LocalSendTransferService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val data = runCatching { JSONObject(intent?.getStringExtra("status").orEmpty()) }.getOrElse { JSONObject() }
        if (!data.optBoolean("active")) { stopSelf(); return START_NOT_STICKY }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val title = data.optString("title").ifBlank { applicationInfo.loadLabel(packageManager).toString() }
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW))
        val pending = PendingIntent.getActivity(this, 0, Intent(this, KuiklyRenderActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        val total = data.optLong("total", 0)
        val bytes = data.optLong("bytes", 0)
        val notification = NotificationCompat.Builder(this, CHANNEL).setSmallIcon(android.R.drawable.stat_sys_upload)
            .setContentTitle(title).setContentText(data.optString("text")).setContentIntent(pending)
            .setOngoing(true).setOnlyAlertOnce(true).setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setProgress(10000, if (total > 0) (bytes.toDouble() / total * 10000).toInt().coerceIn(0, 10000) else 0, total <= 0).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(NOTIFICATION_ID, notification)
        if (wakeLock?.isHeld != true) wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:transfer").apply { setReferenceCounted(false); acquire(30 * 60 * 1000L) }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }; wakeLock = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "active-transfers"
        private const val NOTIFICATION_ID = 53317
        fun update(context: Context, data: JSONObject) {
            val intent = Intent(context, LocalSendTransferService::class.java).putExtra("status", data.toString())
            if (!data.optBoolean("active")) context.stopService(intent)
            else if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
            data.optJSONObject("completed")?.let { notifyCompleted(context, it) }
        }
        fun stop(context: Context) { context.stopService(Intent(context, LocalSendTransferService::class.java)) }

        private fun notifyCompleted(context: Context, data: JSONObject) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val title = data.optString("title").ifBlank { context.applicationInfo.loadLabel(context.packageManager).toString() }
            if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW))
            val pending = PendingIntent.getActivity(context, 0, Intent(context, KuiklyRenderActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(if (data.optBoolean("success")) android.R.drawable.stat_sys_upload_done else android.R.drawable.stat_notify_error)
                .setContentTitle(title).setContentText(data.optString("text")).setContentIntent(pending).setAutoCancel(true).build()
            manager.notify(100000 + (data.optString("id").hashCode() and 0x7fffffff) % 100000000, notification)
        }
    }
}
