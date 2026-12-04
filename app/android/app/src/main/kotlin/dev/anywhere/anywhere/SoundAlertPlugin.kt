package dev.anywhere.anywhere

import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.PI
import kotlin.math.sin

/**
 * Synthesizes subtle, distinct tactile alert tones (`blocked` vs `done`) using
 * `AudioAttributes.USAGE_NOTIFICATION_EVENT`, strictly respecting system ringer mute and DND.
 */
class SoundAlertPlugin(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val notificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private val executor: ExecutorService = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "anywhere-sound-alert").apply { isDaemon = true }
    }
    private val pendingBlockedTone = AtomicReference<Boolean?>(null)
    private val workerScheduled = AtomicBoolean(false)
    @Volatile
    private var disposed = false

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSystemMuted" -> result.success(isSystemMuted())
            "playAlert" -> {
                val kind = call.argument<String>("kind") ?: "done"
                val muted = call.argument<Boolean>("muted") ?: false
                val preview = call.argument<Boolean>("preview") ?: false
                if (!preview && (muted || isSystemMuted())) {
                    result.success(false)
                    return
                }
                playSynthesizedTone(kind == "blocked")
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun isSystemMuted(): Boolean {
        val ringerMuted = audioManager.ringerMode != AudioManager.RINGER_MODE_NORMAL
        val dndActive = notificationManager.currentInterruptionFilter !=
            NotificationManager.INTERRUPTION_FILTER_ALL
        return ringerMuted || dndActive
    }

    private fun playSynthesizedTone(isBlocked: Boolean) {
        if (disposed) return
        // Coalesce rapid bursts so at most one follow-up tone plays after the current tone finishes.
        pendingBlockedTone.set(isBlocked)
        if (!workerScheduled.compareAndSet(false, true)) return
        runCatching {
            executor.execute {
                try {
                    while (!disposed) {
                        val nextBlocked = pendingBlockedTone.getAndSet(null) ?: break
                        playToneSync(nextBlocked)
                    }
                } finally {
                    workerScheduled.set(false)
                    // Re-schedule if another alert arrived right before releasing the worker flag.
                    if (!disposed && pendingBlockedTone.get() != null) {
                        val retry = pendingBlockedTone.getAndSet(null)
                        if (retry != null) {
                            playSynthesizedTone(retry)
                        }
                    }
                }
            }
        }.onFailure {
            workerScheduled.set(false)
        }
    }

    private fun playToneSync(isBlocked: Boolean) {
        val pcm = if (isBlocked) {
            synthesizeTwoNoteTone(520.0, 440.0, 65, 85)
        } else {
            synthesizeTwoNoteTone(660.0, 880.0, 50, 65)
        }
        var track: AudioTrack? = null
        try {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val format = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(SAMPLE_RATE)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .build()
            val byteLen = pcm.size * 2
            track = AudioTrack.Builder()
                .setAudioAttributes(attrs)
                .setAudioFormat(format)
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(byteLen)
                .build()
            track.write(pcm, 0, pcm.size)
            track.play()
            val durationMs = (pcm.size * 1000L / SAMPLE_RATE) + 40L
            Thread.sleep(durationMs)
            track.stop()
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        } catch (_: Throwable) {
            // Audio playback is best-effort and must never crash the host.
        } finally {
            runCatching { track?.release() }
        }
    }

    private fun synthesizeTwoNoteTone(
        freqA: Double,
        freqB: Double,
        msA: Int,
        msB: Int,
    ): ShortArray {
        val countA = SAMPLE_RATE * msA / 1000
        val countB = SAMPLE_RATE * msB / 1000
        val out = ShortArray(countA + countB)
        fillSineNote(out, 0, countA, freqA)
        fillSineNote(out, countA, countB, freqB)
        return out
    }

    private fun fillSineNote(buf: ShortArray, offset: Int, count: Int, freqHz: Double) {
        val amplitude = 0.22 * Short.MAX_VALUE
        val fadeSamples = (count / 6).coerceAtLeast(1)
        for (i in 0 until count) {
            val env = when {
                i < fadeSamples -> i.toDouble() / fadeSamples
                i > count - fadeSamples -> (count - i).toDouble() / fadeSamples
                else -> 1.0
            }
            val angle = 2.0 * PI * freqHz * i / SAMPLE_RATE
            buf[offset + i] = (sin(angle) * amplitude * env).toInt().toShort()
        }
    }

    fun dispose() {
        disposed = true
        pendingBlockedTone.set(null)
        channel.setMethodCallHandler(null)
        executor.shutdownNow()
    }

    companion object {
        const val CHANNEL_NAME = "dev.anywhere/sound_alert"
        private const val SAMPLE_RATE = 22050
    }
}
