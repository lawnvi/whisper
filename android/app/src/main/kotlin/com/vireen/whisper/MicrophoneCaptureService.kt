package com.vireen.whisper

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Keeps the microphone open while this phone is another device's microphone
 * and the screen is off: without a foreground service of type microphone,
 * Android gives an app in the background silence. It has to be started while
 * the app is in front, so it runs from the user turning it on until off, not
 * per capture.
 */
class MicrophoneCaptureService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        fun text(key: String) = intent?.getStringExtra(key) ?: ""
        val notification = UnifiedForegroundNotification.setMicrophone(
            this,
            UnifiedForegroundNotification.MicrophoneState(
                title = text(EXTRA_TITLE).ifBlank { "Whisper" },
                device = text(EXTRA_DEVICE),
                mutedText = text(EXTRA_MUTED_TEXT),
                liveText = text(EXTRA_LIVE_TEXT),
                muteLabel = text(EXTRA_MUTE_LABEL),
                unmuteLabel = text(EXTRA_UNMUTE_LABEL),
                stopLabel = text(EXTRA_STOP_LABEL),
                muted = intent?.getBooleanExtra(EXTRA_MUTED, false) ?: false,
            ),
        )
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(
                    UnifiedForegroundNotification.NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(UnifiedForegroundNotification.NOTIFICATION_ID, notification)
            }
            isRunning = true
        } catch (_: RuntimeException) {
            // Not allowed now (no permission, or started from the background):
            // capture still works while the app is in front.
            UnifiedForegroundNotification.clearMicrophone(this)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        isRunning = false
        stopForeground(STOP_FOREGROUND_DETACH)
        UnifiedForegroundNotification.clearMicrophone(this)
        UnifiedForegroundNotification.publishCurrent(this)
        super.onDestroy()
    }

    companion object {
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_DEVICE = "device"
        private const val EXTRA_MUTED_TEXT = "mutedText"
        private const val EXTRA_LIVE_TEXT = "liveText"
        private const val EXTRA_MUTE_LABEL = "muteLabel"
        private const val EXTRA_UNMUTE_LABEL = "unmuteLabel"
        private const val EXTRA_STOP_LABEL = "stopLabel"
        private const val EXTRA_MUTED = "muted"

        @Volatile
        var isRunning = false
            private set

        /** [labels] are the notification's words, keyed as Dart sends them. */
        fun start(context: Context, labels: Map<String, String>, muted: Boolean) {
            val intent = Intent(context, MicrophoneCaptureService::class.java)
                .putExtra(EXTRA_MUTED, muted)
            for (key in listOf(
                EXTRA_TITLE,
                EXTRA_DEVICE,
                EXTRA_MUTED_TEXT,
                EXTRA_LIVE_TEXT,
                EXTRA_MUTE_LABEL,
                EXTRA_UNMUTE_LABEL,
                EXTRA_STOP_LABEL,
            )) {
                intent.putExtra(key, labels[key] ?: "")
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: RuntimeException) {
                // ForegroundServiceStartNotAllowedException and the like.
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, MicrophoneCaptureService::class.java))
        }
    }
}

/** The notification's mute, unmute and disconnect buttons. */
class MicrophoneControlReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.getStringExtra(EXTRA_ACTION) ?: return
        AudioSharePlugin.dispatchMicrophoneControl(action)
    }

    companion object {
        const val EXTRA_ACTION = "action"
    }
}
