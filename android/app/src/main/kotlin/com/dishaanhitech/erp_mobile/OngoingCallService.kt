package com.dishaanhitech.erp_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Runs only during a call. Android silences the microphone of an app that is
 * not on screen, unless a service like this one shows that it is in use.
 */
class OngoingCallService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val note = notification(intent?.getStringExtra("name") ?: "")
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                var types = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                if (intent?.getBooleanExtra("video", false) == true) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
                startForeground(ID, note, types)
            } else {
                startForeground(ID, note)
            }
        } catch (e: Exception) {
            // not allowed now (the app left the screen, or no permission): the call goes on without it
            stopSelf()
        }
        return START_NOT_STICKY
    }

    /** The app was swiped away, and the call with it. */
    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    private fun notification(name: String): Notification {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "Ongoing call", NotificationManager.IMPORTANCE_LOW))
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return builder
            .setSmallIcon(R.drawable.ic_stat_erp)
            .setContentTitle(if (name.isBlank()) "Call in progress" else "Call with $name")
            .setContentText("Tap to return to the call")
            .setCategory(Notification.CATEGORY_CALL)
            .setOngoing(true)
            .setUsesChronometer(true)
            .setContentIntent(PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE))
            .build()
    }

    private companion object {
        const val ID = 7302
        const val CHANNEL = "erp_ongoing_call"
    }
}
