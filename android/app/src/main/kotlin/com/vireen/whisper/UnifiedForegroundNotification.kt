package com.vireen.whisper

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.support.v4.media.session.MediaSessionCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.drawable.IconCompat

/**
 * Keeps every Whisper foreground workload on one app-level notification.
 *
 * Android still tracks the LAN, transfer, and playback services independently,
 * but notification records are keyed by package and id. Sharing one id and one
 * renderer avoids stacking three near-identical notifications while preserving
 * each service's declared foreground-service type.
 */
object UnifiedForegroundNotification {
    const val CHANNEL_ID = "whisper.keep_alive"
    const val NOTIFICATION_ID = 10021

    private const val DEFAULT_CHANNEL_NAME = "Whisper"
    private const val DEFAULT_CHANNEL_DESCRIPTION =
        "Whisper background connection and activity"
    private const val PREFS_NAME = "whisper.keep_alive.channel"
    private const val PREF_CHANNEL_NAME = "channelName"
    private const val PREF_CHANNEL_DESCRIPTION = "channelDescription"

    /** 和岛一样的蓝:进度条、图标着色。 */
    private const val TRANSFER_BLUE = 0xFF0090FF.toInt()
    private const val PERMILLE = 1000

    private data class KeepAliveState(
        val title: String,
        val text: String,
        val progress: Int?,
        val indeterminate: Boolean,
    )

    /**
     * [direction] 是 "out"、"in" 或 "both";[peer] 是对方的样子
     * ("phone"、"computer"),不止一台时为空。
     */
    private data class TransferState(
        val title: String,
        val text: String,
        val progress: Int?,
        /** 千分比:进度条按它画,一次只挪一点点,看起来是连续的。 */
        val permille: Int = 0,
        val direction: String = "out",
        val peer: String? = null,
        val stopLabel: String = "",
        val detail: String = "",
    )

    private data class MediaState(
        val state: String,
        val title: String,
        val subtitle: String,
        val canResume: Boolean,
        val pauseLabel: String,
        val playLabel: String,
        val disconnectLabel: String,
        val sessionToken: MediaSessionCompat.Token?,
    )

    data class FinishResult(
        val notification: Notification,
        val hasForegroundOwner: Boolean,
    )

    private var keepAlive: KeepAliveState? = null
    private var transfer: TransferState? = null
    private var media: MediaState? = null

    /** The title while this phone is another device's microphone. */
    /** This phone as another device's microphone, with its buttons. */
    data class MicrophoneState(
        val title: String,
        /** The other device's name, under "listening" while it is open. */
        val device: String,
        val mutedText: String,
        val liveText: String,
        val muteLabel: String,
        val unmuteLabel: String,
        val stopLabel: String,
        val muted: Boolean,
        /** When it last opened (wall clock), for the time on the island. */
        val openedAt: Long = System.currentTimeMillis(),
    )

    private var microphone: MicrophoneState? = null

    @Synchronized
    fun bootstrap(context: Context): Notification {
        ensureChannel(context)
        return buildCurrent(context)
            ?: baseBuilder(context, "Whisper", "Keeping connection alive")
                .setOngoing(true)
                .build()
    }

    /** What the shared notification shows now, or null when nothing holds it. */
    @Synchronized
    fun current(context: Context): Notification? = buildCurrent(context)

    @Synchronized
    fun setKeepAlive(
        context: Context,
        title: String,
        text: String,
        progress: Int?,
        indeterminate: Boolean,
        channelName: String,
        channelDescription: String,
    ): Notification {
        persistChannelText(context, channelName, channelDescription)
        keepAlive = KeepAliveState(title, text, progress, indeterminate)
        return buildCurrent(context)!!
    }

    @Synchronized
    fun setMicrophone(context: Context, state: MicrophoneState): Notification {
        val before = microphone
        // Posted again while open (new words): the time goes on.
        microphone = if (before != null && !before.muted && !state.muted) {
            state.copy(openedAt = before.openedAt)
        } else {
            state
        }
        MicrophoneIsland.sync(context, microphone)
        return buildCurrent(context)!!
    }

    @Synchronized
    fun setMicrophoneMuted(context: Context, muted: Boolean) {
        val state = microphone ?: return
        if (state.muted == muted) return
        microphone = if (muted) {
            state.copy(muted = true)
        } else {
            state.copy(muted = false, openedAt = System.currentTimeMillis())
        }
        publishCurrent(context)
        MicrophoneIsland.sync(context, microphone)
    }

    @Synchronized
    fun clearMicrophone(context: Context): Notification? {
        microphone = null
        MicrophoneIsland.sync(context, null)
        return buildCurrent(context)
    }

    @Synchronized
    fun clearKeepAlive(context: Context): Notification? {
        keepAlive = null
        return buildCurrent(context)
    }

    @Synchronized
    fun setTransferProgress(
        context: Context,
        title: String,
        text: String,
        progress: Int,
        permille: Int,
        direction: String,
        peer: String?,
        stopLabel: String,
        detail: String,
        channelName: String,
        channelDescription: String,
    ): Notification {
        persistChannelText(context, channelName, channelDescription)
        transfer = TransferState(
            title,
            text,
            progress.coerceIn(0, 100),
            permille.coerceIn(0, PERMILLE),
            direction,
            peer,
            stopLabel,
            detail,
        )
        return buildCurrent(context)!!
    }

    @Synchronized
    fun setTransferStatus(
        context: Context,
        title: String,
        text: String,
        channelName: String,
        channelDescription: String,
    ): Notification {
        persistChannelText(context, channelName, channelDescription)
        transfer = TransferState(title, text, null)
        return buildCurrent(context)!!
    }

    @Synchronized
    fun finishTransfer(context: Context, title: String, text: String): FinishResult {
        transfer = null
        val current = buildCurrent(context)
        if (current != null) {
            return FinishResult(current, true)
        }
        ensureChannel(context)
        return FinishResult(
            baseBuilder(context, title, text)
                .setOngoing(false)
                .setAutoCancel(true)
                .build(),
            false,
        )
    }

    @Synchronized
    fun cancelTransfer(context: Context): Notification? {
        transfer = null
        return buildCurrent(context)
    }

    @Synchronized
    fun clearTransfer(context: Context): Notification? {
        transfer = null
        return buildCurrent(context)
    }

    @Synchronized
    fun setMedia(
        context: Context,
        state: String,
        title: String,
        subtitle: String,
        canResume: Boolean,
        pauseLabel: String,
        playLabel: String,
        disconnectLabel: String,
        channelName: String,
        sessionToken: MediaSessionCompat.Token?,
    ): Notification {
        persistChannelText(context, channelName, "")
        media = MediaState(
            state,
            title,
            subtitle,
            canResume,
            pauseLabel,
            playLabel,
            disconnectLabel,
            sessionToken,
        )
        return buildCurrent(context)!!
    }

    @Synchronized
    fun clearMedia(context: Context): Notification? {
        media = null
        return buildCurrent(context)
    }

    @Synchronized
    fun publishCurrent(context: Context) {
        val manager = notificationManager(context)
        val current = buildCurrent(context)
        if (current == null) {
            manager.cancel(NOTIFICATION_ID)
        } else {
            manager.notify(NOTIFICATION_ID, current)
        }
    }

    private fun buildCurrent(context: Context): Notification? {
        ensureChannel(context)
        media?.takeIf(::isActiveMedia)?.let { state ->
            return buildMediaNotification(context, state)
        }

        transfer?.let { state ->
            val builder = baseBuilder(context, state.title, state.text)
                .setOngoing(true)
            if (media == null) {
                // 状态栏和系统的岛(超级岛、流体云、原子岛)左边放的就是这个
                // 图标:看得出是发还是收。
                builder.setSmallIcon(transferIcon(state.direction))
                    .setColor(TRANSFER_BLUE)
            }
            val progress = state.progress
            if (progress != null) {
                // ProgressStyle and MediaStyle are mutually exclusive. While
                // audio is active, keep the transfer text/progress but retain
                // the media session and its controls in the unified card.
                if (media == null && supportsLiveUpdates(context)) {
                    builder.setStyle(transferProgressStyle(context, state))
                    // 超级岛右边那一格:优先显示它,没有才显示标题(文件名太长)。
                    if (NotificationArt.islandShowsShortText()) {
                        builder.setShortCriticalText("$progress%")
                    }
                    builder.setRequestPromotedOngoing(true)
                    // 百分比在胶囊上,展开后文字换成从哪来、多快。
                    if (state.detail.isNotBlank()) {
                        builder.setContentText(state.detail)
                    }
                    if (state.stopLabel.isNotBlank()) {
                        builder.addAction(0, state.stopLabel, stopIntent(context))
                    }
                } else {
                    builder.setProgress(PERMILLE, state.permille, false)
                }
            }
            media?.let { mediaState ->
                addMediaControls(context, builder, mediaState)
            }
            return builder.build()
        }

        media?.let { state ->
            return buildMediaNotification(context, state)
        }

        microphone?.let { state ->
            val live = !state.muted
            // 开着时就两行:「收音中」和对方的名字,只留「静音」。不放大图标:
            // HyperOS 把它画在右边,和左边的麦克风重复。
            val builder = if (live) {
                baseBuilder(context, state.liveText, state.device.ifBlank { state.title })
            } else {
                baseBuilder(context, state.title, state.mutedText)
            }
                .setSmallIcon(R.drawable.ic_stat_microphone)
                .setColor(TRANSFER_BLUE)
                .setOngoing(true)
            if (live) {
                // 开着时上系统的岛(超级岛等),锁屏时也是:胶囊上的时间往上走,
                // 不用解锁也知道电脑那边正在用它。静音就回到普通通知,岛也
                // 收起来。锁屏上用的那份不露设备名,但同样是岛。
                openMicrophone(context, builder, state)
                builder.setPublicVersion(
                    openMicrophone(
                        context,
                        baseBuilder(context, state.liveText, "Whisper")
                            .setSmallIcon(R.drawable.ic_stat_microphone)
                            .setColor(TRANSFER_BLUE)
                            .setOngoing(true),
                        state,
                    ).build(),
                )
            }
            if (state.muteLabel.isNotBlank()) {
                builder.addAction(
                    0,
                    if (state.muted) state.unmuteLabel else state.muteLabel,
                    microphoneControlIntent(context, if (state.muted) "unmute" else "mute", 31),
                )
            }
            if (state.muted && state.stopLabel.isNotBlank()) {
                builder.addAction(0, state.stopLabel, microphoneControlIntent(context, "stop", 32))
            }
            return builder.build()
        }

        keepAlive?.let { state ->
            val builder = baseBuilder(context, state.title, state.text)
                .setOngoing(true)
            if (state.indeterminate) {
                builder.setProgress(100, 0, true)
            } else if (state.progress != null) {
                builder.setProgress(100, state.progress.coerceIn(0, 100), false)
            }
            return builder.build()
        }
        return null
    }

    /** The open microphone as a live update: the island, with the time. */
    private fun openMicrophone(
        context: Context,
        builder: NotificationCompat.Builder,
        state: MicrophoneState,
    ): NotificationCompat.Builder {
        builder.setWhen(state.openedAt)
            .setShowWhen(true)
            .setUsesChronometer(true)
        if (supportsLiveUpdates(context)) {
            builder.setRequestPromotedOngoing(true)
            if (NotificationArt.islandShowsShortText()) {
                builder.setShortCriticalText(MicrophoneIsland.elapsed(state.openedAt))
            }
        }
        return builder
    }

    private fun microphoneControlIntent(
        context: Context,
        action: String,
        requestCode: Int,
    ): PendingIntent = PendingIntent.getBroadcast(
        context,
        requestCode,
        Intent(context, MicrophoneControlReceiver::class.java)
            .putExtra(MicrophoneControlReceiver.EXTRA_ACTION, action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun stopIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        7,
        Intent(context, TransferStopReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun transferIcon(direction: String): Int = when (direction) {
        "in" -> R.drawable.ic_stat_receive
        "both" -> R.drawable.ic_stat_transfer
        else -> R.drawable.ic_stat_send
    }

    /** 蓝色的进度条,两头是这台手机和对方:从哪到哪一眼看得出。 */
    private fun transferProgressStyle(
        context: Context,
        state: TransferState,
    ): NotificationCompat.ProgressStyle {
        val style = NotificationCompat.ProgressStyle()
            .setProgressSegments(
                listOf(NotificationCompat.ProgressStyle.Segment(PERMILLE).setColor(TRANSFER_BLUE)),
            )
            .setProgress(state.permille)
        val there = when (state.peer) {
            "phone" -> R.drawable.ic_device_phone
            "computer" -> R.drawable.ic_device_computer
            else -> null
        }
        if (there != null && state.direction != "both") {
            val here = IconCompat.createWithResource(context, R.drawable.ic_device_phone)
            val other = IconCompat.createWithResource(context, there)
            if (state.direction == "in") {
                style.setProgressStartIcon(other).setProgressEndIcon(here)
            } else {
                style.setProgressStartIcon(here).setProgressEndIcon(other)
            }
        }
        return style
    }

    private fun isActiveMedia(state: MediaState): Boolean =
        state.state == MediaPlaybackService.STATE_PLAYING ||
            state.state == MediaPlaybackService.STATE_BUFFERING

    private fun buildMediaNotification(context: Context, state: MediaState): Notification {
        val builder = baseBuilder(context, state.title, state.subtitle)
            .setOngoing(isActiveMedia(state))
        addMediaControls(context, builder, state)
        return builder.build()
    }

    private fun addMediaControls(
        context: Context,
        builder: NotificationCompat.Builder,
        state: MediaState,
    ) {
        // 状态栏和系统的岛左边放的就是这个图标:放声音就是波形,不是消息气泡。
        builder.setSmallIcon(R.drawable.ic_stat_audio)
            .setColor(TRANSFER_BLUE)
        if (state.state == MediaPlaybackService.STATE_PLAYING ||
            state.state == MediaPlaybackService.STATE_BUFFERING
        ) {
            builder.addAction(
                android.R.drawable.ic_media_pause,
                state.pauseLabel,
                mediaControlIntent(context, "pause", 1),
            )
        } else if (state.canResume) {
            builder.addAction(
                android.R.drawable.ic_media_play,
                state.playLabel,
                mediaControlIntent(context, "resume", 2),
            )
        }
        builder.addAction(
            android.R.drawable.ic_menu_close_clear_cancel,
            state.disconnectLabel,
            mediaControlIntent(context, "disconnect", 3),
        )
        val hasPlaybackAction =
            state.state == MediaPlaybackService.STATE_PLAYING ||
                state.state == MediaPlaybackService.STATE_BUFFERING ||
                state.canResume
        val style = androidx.media.app.NotificationCompat.MediaStyle()
            .setMediaSession(state.sessionToken)
        if (hasPlaybackAction) {
            style.setShowActionsInCompactView(0, 1)
        } else {
            style.setShowActionsInCompactView(0)
        }
        builder.setStyle(style)
    }

    private fun baseBuilder(
        context: Context,
        title: String,
        text: String,
    ): NotificationCompat.Builder {
        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(R.drawable.ic_stat_whisper)
            .setContentIntent(contentIntent(context))
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
    }

    private fun contentIntent(context: Context): PendingIntent {
        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: Intent(context, MainActivity::class.java)
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun mediaControlIntent(
        context: Context,
        action: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MediaControlReceiver::class.java)
            .putExtra(MediaPlaybackService.EXTRA_CONTROL_ACTION, action)
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun supportsLiveUpdates(context: Context): Boolean {
        return Build.VERSION.SDK_INT >= 36 &&
            NotificationManagerCompat.from(context).canPostPromotedNotifications()
    }

    private fun persistChannelText(
        context: Context,
        suggestedName: String,
        suggestedDescription: String,
    ) {
        if (suggestedName.isBlank() && suggestedDescription.isBlank()) {
            return
        }
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existingName = prefs.getString(PREF_CHANNEL_NAME, null)
        val existingDescription = prefs.getString(PREF_CHANNEL_DESCRIPTION, null)
        prefs.edit()
            .putString(
                PREF_CHANNEL_NAME,
                existingName?.takeIf { it.isNotBlank() }
                    ?: suggestedName.takeIf { it.isNotBlank() }
                    ?: DEFAULT_CHANNEL_NAME,
            )
            .putString(
                PREF_CHANNEL_DESCRIPTION,
                existingDescription?.takeIf { it.isNotBlank() }
                    ?: suggestedDescription.takeIf { it.isNotBlank() }
                    ?: DEFAULT_CHANNEL_DESCRIPTION,
            )
            .apply()
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val channelName = prefs.getString(PREF_CHANNEL_NAME, DEFAULT_CHANNEL_NAME)
            ?.takeIf { it.isNotBlank() } ?: DEFAULT_CHANNEL_NAME
        val channelDescription =
            prefs.getString(PREF_CHANNEL_DESCRIPTION, DEFAULT_CHANNEL_DESCRIPTION)
                ?.takeIf { it.isNotBlank() } ?: DEFAULT_CHANNEL_DESCRIPTION
        val channel = NotificationChannel(
            CHANNEL_ID,
            channelName,
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = channelDescription
            setShowBadge(false)
        }
        notificationManager(context).createNotificationChannel(channel)
    }

    private fun notificationManager(context: Context): NotificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
}

/** 实时更新上的"停止":和岛上卡片的同一件事。 */
class TransferStopReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        IslandOverlay.onStop?.invoke()
    }
}
