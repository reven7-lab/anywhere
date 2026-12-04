package dev.anywhere.anywhere

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.ModelDownloadListener
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Wraps Android `SpeechRecognizer` with partial results, live RMS dB waveform levels,
 * runtime `RECORD_AUDIO` permission handling, and offline model preparation.
 */
class SpeechDictationPlugin(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private var eventSink: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null
    private var pendingPermResult: MethodChannel.Result? = null
    @Volatile
    private var offlineReady: Boolean = false
    @Volatile
    private var offlineDownloading: Boolean = false

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasMicrophonePermission" -> result.success(hasAudioPermission())
            "requestMicrophonePermission" -> requestAudioPermission(result)
            "isRecognitionAvailable" ->
                result.success(SpeechRecognizer.isRecognitionAvailable(activity))
            "startListening" -> {
                val mode = call.argument<String>("mode") ?: "system"
                val localeId = call.argument<String>("localeId")
                startListening(mode == "offline", localeId, result)
            }
            "stopListening" -> {
                mainHandler.post { recognizer?.stopListening() }
                result.success(null)
            }
            "cancelListening" -> {
                mainHandler.post {
                    recognizer?.cancel()
                    emitEvent(mapOf("state" to "idle", "rmsDb" to 0.0))
                }
                result.success(null)
            }
            "getOfflineModelStatus" -> {
                queryOfflineModelStatus(result)
            }
            "prepareOfflineModel" -> {
                val localeId = call.argument<String>("localeId")
                triggerOfflineModelDownload(localeId, result)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun hasAudioPermission(): Boolean =
        ContextCompat.checkSelfPermission(activity, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestAudioPermission(result: MethodChannel.Result) {
        if (hasAudioPermission()) {
            result.success(true)
            return
        }
        if (pendingPermResult != null) {
            result.error("busy", "microphone permission request already pending", null)
            return
        }
        pendingPermResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.RECORD_AUDIO),
            REQ_RECORD_AUDIO,
        )
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQ_RECORD_AUDIO || pendingPermResult == null) {
            return false
        }
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermResult?.success(granted)
        pendingPermResult = null
        return true
    }

    private fun startListening(
        preferOffline: Boolean,
        localeId: String?,
        result: MethodChannel.Result,
    ) {
        if (!hasAudioPermission()) {
            emitEvent(
                mapOf(
                    "state" to "permissionDenied",
                    "errorMessage" to "Microphone permission required",
                ),
            )
            result.success(null)
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
            emitEvent(
                mapOf(
                    "state" to "error",
                    "errorMessage" to "Speech recognition service unavailable on this device",
                ),
            )
            result.success(null)
            return
        }
        mainHandler.post {
            ensureRecognizer()
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                )
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, preferOffline)
                if (!localeId.isNullOrBlank()) {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeId)
                }
            }
            recognizer?.startListening(intent)
            emitEvent(mapOf("state" to "listening", "rmsDb" to 0.0))
        }
        result.success(null)
    }

    private fun queryOfflineModelStatus(result: MethodChannel.Result) {
        if (offlineReady) {
            result.success("ready")
            return
        }
        if (offlineDownloading) {
            result.success("downloading")
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        ) {
            mainHandler.post {
                val sr = ensureRecognizer()
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                var replied = false
                try {
                    sr.checkRecognitionSupport(
                        intent,
                        ContextCompat.getMainExecutor(activity),
                        object : RecognitionSupportCallback {
                            override fun onSupportResult(recognitionSupport: RecognitionSupport) {
                                if (replied) return
                                replied = true
                                val installed = recognitionSupport.installedOnDeviceLanguages
                                val ready = installed.isNotEmpty()
                                offlineReady = ready
                                result.success(if (ready) "ready" else "notInstalled")
                            }

                            override fun onError(error: Int) {
                                if (replied) return
                                replied = true
                                result.success("notInstalled")
                            }
                        },
                    )
                } catch (_: Throwable) {
                    if (!replied) {
                        replied = true
                        result.success("notInstalled")
                    }
                }
            }
            return
        }
        result.success("notInstalled")
    }

    private fun triggerOfflineModelDownload(localeId: String?, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        ) {
            mainHandler.post {
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    if (!localeId.isNullOrBlank()) {
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeId)
                    }
                }
                val sr = ensureRecognizer()
                offlineDownloading = true
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    runCatching {
                        sr.triggerModelDownload(
                            intent,
                            ContextCompat.getMainExecutor(activity),
                            object : ModelDownloadListener {
                                override fun onProgress(completedPercent: Int) {}

                                override fun onSuccess() {
                                    offlineDownloading = false
                                    offlineReady = true
                                }

                                override fun onScheduled() {
                                    offlineDownloading = true
                                }

                                override fun onError(error: Int) {
                                    offlineDownloading = false
                                    offlineReady = false
                                }
                            },
                        )
                    }.onFailure {
                        offlineDownloading = false
                    }
                } else {
                    runCatching { sr.triggerModelDownload(intent) }.onFailure {
                        offlineDownloading = false
                    }
                }
            }
            result.success("downloading")
            return
        }
        result.success(if (offlineReady) "ready" else "notInstalled")
    }

    private fun ensureRecognizer(): SpeechRecognizer {
        recognizer?.let { return it }
        val sr = SpeechRecognizer.createSpeechRecognizer(activity)
        sr.setRecognitionListener(
            object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {
                    emitEvent(mapOf("state" to "listening", "rmsDb" to 0.0))
                }

                override fun onBeginningOfSpeech() {}

                override fun onRmsChanged(rmsdB: Float) {
                    emitEvent(mapOf("state" to "listening", "rmsDb" to rmsdB.toDouble()))
                }

                override fun onBufferReceived(buffer: ByteArray?) {}

                override fun onEndOfSpeech() {
                    emitEvent(mapOf("state" to "processing", "rmsDb" to 0.0))
                }

                override fun onError(error: Int) {
                    emitEvent(
                        mapOf(
                            "state" to "error",
                            "rmsDb" to 0.0,
                            "errorMessage" to "speech recognition error ($error)",
                        ),
                    )
                }

                override fun onResults(results: Bundle?) {
                    val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    val text = matches?.firstOrNull().orEmpty()
                    emitEvent(
                        mapOf(
                            "state" to "idle",
                            "finalText" to text,
                            "rmsDb" to 0.0,
                        ),
                    )
                }

                override fun onPartialResults(partialResults: Bundle?) {
                    val matches =
                        partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    val text = matches?.firstOrNull().orEmpty()
                    emitEvent(
                        mapOf(
                            "state" to "listening",
                            "partialText" to text,
                        ),
                    )
                }

                override fun onEvent(eventType: Int, params: Bundle?) {}
            },
        )
        recognizer = sr
        return sr
    }

    private fun emitEvent(map: Map<String, Any>) {
        mainHandler.post { eventSink?.success(map) }
    }

    fun dispose() {
        mainHandler.post {
            recognizer?.destroy()
            recognizer = null
        }
        pendingPermResult = null
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    companion object {
        const val METHOD_CHANNEL = "dev.anywhere/speech_dictation"
        const val EVENT_CHANNEL = "dev.anywhere/speech_dictation_events"
        private const val REQ_RECORD_AUDIO = 4201
    }
}
