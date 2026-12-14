package com.vireen.whisper

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AudioEffect
import android.media.audiofx.NoiseSuppressor
import android.os.Process

/**
 * The phone's microphone for an audio group with purpose "microphone":
 * mono 16-bit PCM in frames of [frameDurationMs], handed to [onFrame] on its
 * own thread. VOICE_COMMUNICATION gets the system's voice tuning (noise
 * suppression and, where there is one, echo cancelling).
 *
 * Muted, the microphone is let go (the system's indicator goes out) and
 * silence goes on at the same pace: the other device keeps its microphone,
 * and unmuting only opens the microphone again, which takes tens of
 * milliseconds rather than a new connection.
 */
internal class MicrophoneCapture(
    val sessionId: String,
    private val frameDurationMs: Int,
    muted: Boolean,
    private val onFrame: (sequence: Long, captureTimeMicros: Long, sampleRate: Int, pcm: ByteArray) -> Unit,
    private val onError: (code: String) -> Unit,
) {
    @Volatile
    private var running = false

    @Volatile
    var muted: Boolean = muted

    private val lock = Any()
    private var record: AudioRecord? = null
    private var thread: Thread? = null
    private val effects = mutableListOf<AudioEffect>()
    private var rate = 0

    /** Throws with "capture-permission" or "capture-unsupported" when it can't open. */
    fun start() {
        // Opened once here, muted or not, so that a missing permission or a
        // busy microphone fails now and the rate is known.
        val opened = open() ?: throw IllegalStateException("capture-unsupported")
        synchronized(lock) { record = opened }
        running = true
        thread = Thread({ loop() }, "whisper-microphone").apply { start() }
    }

    fun stop() {
        running = false
        synchronized(lock) {
            try {
                record?.stop() // wakes a blocked read
            } catch (_: IllegalStateException) {
            }
        }
        thread?.join(THREAD_JOIN_MILLIS)
        thread = null
        close()
    }

    private fun loop() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        val frameBytes = rate * frameDurationMs / 1000 * 2
        val frameNanos = frameDurationMs * 1_000_000L
        var sequence = 0L
        var silentDue = 0L
        while (running) {
            if (muted) {
                close()
                val now = System.nanoTime()
                // Late by more than a few frames (the thread was held up):
                // start counting again rather than send a burst.
                if (silentDue == 0L || now - silentDue > frameNanos * 4) silentDue = now
                val wait = silentDue - now
                if (wait > 0) Thread.sleep(wait / 1_000_000L, (wait % 1_000_000L).toInt())
                silentDue += frameNanos
                if (!running) return
                onFrame(sequence++, System.currentTimeMillis() * 1000L, rate, ByteArray(frameBytes))
                continue
            }
            silentDue = 0L
            val audioRecord = synchronized(lock) { record } ?: open()?.also { opened ->
                synchronized(lock) { record = opened }
            }
            if (audioRecord == null) {
                onError("capture-unsupported")
                running = false
                return
            }
            val buffer = ByteArray(frameBytes)
            var filled = 0
            while (filled < frameBytes && running && !muted) {
                val read = audioRecord.read(buffer, filled, frameBytes - filled)
                if (read < 0) {
                    if (running) onError("capture-io")
                    running = false
                    return
                }
                filled += read
            }
            if (!running) return
            if (filled == frameBytes) {
                onFrame(sequence++, System.currentTimeMillis() * 1000L, rate, buffer)
            }
        }
    }

    /** A started recording at [rate], picking the rate on the first call. */
    @SuppressLint("MissingPermission")
    private fun open(): AudioRecord? {
        val rates = if (rate > 0) intArrayOf(rate) else SAMPLE_RATES
        for (candidate in rates) {
            val minBytes = AudioRecord.getMinBufferSize(
                candidate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            if (minBytes <= 0) continue
            val frameBytes = candidate * frameDurationMs / 1000 * 2
            val attempt = try {
                AudioRecord(
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                    candidate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(minBytes, frameBytes * 4),
                )
            } catch (_: SecurityException) {
                throw IllegalStateException("capture-permission")
            }
            if (attempt.state != AudioRecord.STATE_INITIALIZED) {
                attempt.release()
                continue
            }
            enableEffects(attempt.audioSessionId)
            attempt.startRecording()
            if (attempt.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                // Another app holds the microphone, or recording is not allowed now.
                releaseEffects()
                attempt.release()
                return null
            }
            rate = candidate
            return attempt
        }
        return null
    }

    private fun close() {
        val audioRecord = synchronized(lock) {
            val current = record
            record = null
            current
        } ?: return
        try {
            audioRecord.stop()
        } catch (_: IllegalStateException) {
        }
        releaseEffects()
        audioRecord.release()
    }

    private fun enableEffects(audioSessionId: Int) {
        try {
            if (NoiseSuppressor.isAvailable()) {
                NoiseSuppressor.create(audioSessionId)?.let {
                    it.enabled = true
                    effects.add(it)
                }
            }
            if (AcousticEchoCanceler.isAvailable()) {
                AcousticEchoCanceler.create(audioSessionId)?.let {
                    it.enabled = true
                    effects.add(it)
                }
            }
        } catch (_: RuntimeException) {
            // Effects are a bonus; capture goes on without them.
        }
    }

    private fun releaseEffects() {
        effects.forEach { it.release() }
        effects.clear()
    }

    companion object {
        private val SAMPLE_RATES = intArrayOf(48000, 44100, 16000)
        private const val THREAD_JOIN_MILLIS = 500L
    }
}
