package com.vireen.whisper

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock

/**
 * How long the microphone has been open, counted every second on an island,
 * so that a glance tells it is listening when an app on the other device
 * opened it. On the island Whisper draws over other apps for phones whose
 * system has none ([IslandOverlay.needed]); on a Xiaomi system island, the
 * notification posted again with the time as its short text (the system's
 * own timer shows only once the island is opened).
 */
internal object MicrophoneIsland {
    private const val ID = "microphone"
    private const val RANK = 50

    private val main = Handler(Looper.getMainLooper())
    private var context: Context? = null
    private var open: UnifiedForegroundNotification.MicrophoneState? = null

    private val tick = object : Runnable {
        override fun run() {
            put()
            main.postDelayed(this, 1000L)
        }
    }

    fun sync(context: Context, state: UnifiedForegroundNotification.MicrophoneState?) {
        val appContext = context.applicationContext
        main.post {
            this.context = appContext
            open = state?.takeUnless { it.muted }
            main.removeCallbacks(tick)
            val overlay = IslandOverlay.needed(appContext)
            if (open == null || !overlay) IslandOverlay.remove(ID)
            if (open != null && (overlay || NotificationArt.islandShowsShortText())) {
                main.postDelayed(tick, if (overlay) 0L else 1000L)
            }
        }
    }

    /** The time on the island: 0:05. */
    fun elapsed(openedAt: Long): String {
        val seconds = (System.currentTimeMillis() - openedAt).coerceAtLeast(0L) / 1000L
        return "%d:%02d".format(seconds / 60L, seconds % 60L)
    }

    private fun put() {
        val state = open ?: return
        val context = context ?: return
        if (!IslandOverlay.needed(context)) {
            UnifiedForegroundNotification.publishCurrent(context)
            return
        }
        val elapsed = (System.currentTimeMillis() - state.openedAt).coerceAtLeast(0L)
        IslandOverlay.put(
            context,
            IslandOverlay.Item(
                id = ID,
                glyph = IslandOverlay.Glyph.MIC,
                title = state.device.ifBlank { state.title },
                text = state.liveText,
                figure = elapsed(state.openedAt),
                rank = RANK,
                since = SystemClock.elapsedRealtime() - elapsed,
                buttons = listOfNotNull(
                    state.muteLabel.takeIf { it.isNotBlank() }?.let {
                        IslandOverlay.Button(it, IslandOverlay.Role.NEUTRAL) {
                            AudioSharePlugin.dispatchMicrophoneControl("mute")
                        }
                    },
                    state.stopLabel.takeIf { it.isNotBlank() }?.let {
                        IslandOverlay.Button(it, IslandOverlay.Role.DECLINE) {
                            AudioSharePlugin.dispatchMicrophoneControl("stop")
                        }
                    },
                ),
            ),
        )
    }
}
