package dev.anywhere.anywhere

import android.app.Activity
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Handles Android SAF document import, photo gallery/camera capture returning raw bytes,
 * and `ClipboardManager` read/write with `EXTRA_IS_SENSITIVE` on API 33+.
 */
class MediaClipboardPlugin(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private var pendingResult: MethodChannel.Result? = null
    private var pendingRequestCode: Int = 0

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickDocument" -> launchDocumentPicker(call, result)
            "pickImage" -> launchImagePicker(call, result)
            "readClipboardText" -> result.success(readClipboardText())
            "writeClipboardText" -> {
                val text = call.argument<String>("text") ?: ""
                val sensitive = call.argument<Boolean>("sensitive") ?: false
                writeClipboardText(text, sensitive)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun launchDocumentPicker(call: MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("busy", "another picker request is already active", null)
            return
        }
        val mimeTypes = call.argument<List<String>>("mimeTypes") ?: listOf("*/*")
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = if (mimeTypes.size == 1) mimeTypes.first() else "*/*"
            if (mimeTypes.size > 1) {
                putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
            }
        }
        pendingResult = result
        pendingRequestCode = REQ_PICK_DOCUMENT
        activity.startActivityForResult(intent, REQ_PICK_DOCUMENT)
    }

    private fun launchImagePicker(call: MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("busy", "another picker request is already active", null)
            return
        }
        val source = call.argument<String>("source") ?: "gallery"
        pendingResult = result
        if (source == "camera") {
            pendingRequestCode = REQ_CAPTURE_CAMERA
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            if (intent.resolveActivity(activity.packageManager) == null) {
                pendingResult = null
                result.error("camera_unavailable", "no camera activity available", null)
                return
            }
            activity.startActivityForResult(intent, REQ_CAPTURE_CAMERA)
        } else {
            pendingRequestCode = REQ_PICK_GALLERY
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }
            activity.startActivityForResult(intent, REQ_PICK_GALLERY)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != pendingRequestCode || pendingResult == null) {
            return false
        }
        val callback = pendingResult!!
        pendingResult = null
        pendingRequestCode = 0

        if (resultCode != Activity.RESULT_OK || data == null) {
            callback.success(null)
            return true
        }

        if (requestCode == REQ_CAPTURE_CAMERA) {
            val uri = data.data
            if (uri != null) {
                deliverUriBytes(uri, "camera.jpg", "image/jpeg", callback)
                return true
            }
            @Suppress("DEPRECATION")
            val bitmap = data.extras?.get("data") as? Bitmap
            if (bitmap != null) {
                val out = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
                callback.success(
                    mapOf(
                        "filename" to "camera.jpg",
                        "bytes" to out.toByteArray(),
                        "mimeType" to "image/jpeg",
                    ),
                )
            } else {
                callback.success(null)
            }
            return true
        }

        val uri = data.data
        if (uri == null) {
            callback.success(null)
            return true
        }
        deliverUriBytes(uri, "attachment.bin", null, callback)
        return true
    }

    private fun deliverUriBytes(
        uri: Uri,
        fallbackName: String,
        fallbackMime: String?,
        callback: MethodChannel.Result,
    ) {
        try {
            val resolver = activity.contentResolver
            val maxBytes = 16 * 1024 * 1024 // 16 MiB cap prevents OOM / Binder crashes
            val bytes = resolver.openInputStream(uri)?.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buf = ByteArray(16 * 1024)
                var total = 0
                while (true) {
                    val n = input.read(buf)
                    if (n <= 0) break
                    total += n
                    if (total > maxBytes) {
                        callback.error("file_too_large", "Selected file exceeds 16 MiB limit", null)
                        return
                    }
                    out.write(buf, 0, n)
                }
                out.toByteArray()
            }
            if (bytes == null) {
                callback.success(null)
                return
            }
            val name = queryDisplayName(uri) ?: fallbackName
            val mime = resolver.getType(uri) ?: fallbackMime
            callback.success(
                mapOf(
                    "filename" to name,
                    "bytes" to bytes,
                    "mimeType" to mime,
                ),
            )
        } catch (e: Exception) {
            callback.error("file_read_failed", e.message ?: "failed to read selected file", null)
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return activity.contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }
    }

    private fun readClipboardText(): String? {
        val manager = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = manager.primaryClip ?: return null
        if (clip.itemCount == 0) return null
        return clip.getItemAt(0).coerceToText(activity)?.toString()
    }

    private fun writeClipboardText(text: String, sensitive: Boolean) {
        val manager = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = ClipData.newPlainText("anywhere", text)
        if (sensitive && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            clip.description.extras = PersistableBundle().apply {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            }
        }
        manager.setPrimaryClip(clip)
    }

    fun dispose() {
        pendingResult = null
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL_NAME = "dev.anywhere/media_clipboard"
        private const val REQ_PICK_DOCUMENT = 4101
        private const val REQ_PICK_GALLERY = 4102
        private const val REQ_CAPTURE_CAMERA = 4103
    }
}
