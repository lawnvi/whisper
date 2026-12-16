package com.vireen.whisper

import android.app.Activity
import android.content.ClipData
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.os.Handler
import android.os.Looper
import android.system.Os
import android.system.OsConstants
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class AndroidDocumentPickerPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(
            binding.binaryMessenger,
            "com.vireen.whisper/android_document_picker"
        )
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        ioExecutor.shutdown()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachActivity()
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        detachActivity()
    }

    private fun detachActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFiles" -> pickFiles(call, result)
            "readBytes" -> readBytes(call, result)
            "openReadDescriptor" -> openReadDescriptor(call, result)
            "metadata" -> metadata(call, result)
            "loadThumbnail" -> loadThumbnail(call, result)
            "openDocument" -> openDocument(call, result)
            "openFile" -> openFile(call, result)
            "shareDocument" -> shareDocument(call, result)
            "shareFile" -> shareFile(call, result)
            else -> result.notImplemented()
        }
    }

    private fun pickFiles(call: MethodCall, result: MethodChannel.Result) {
        val currentActivity = activity
        if (currentActivity == null) {
            result.error("no_activity", "Android document picker needs an activity", null)
            return
        }
        if (pendingPickResult != null) {
            result.error("picker_busy", "A document picker is already open", null)
            return
        }
        val allowMultiple = call.argument<Boolean>("allowMultiple") ?: true
        pendingPickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, allowMultiple)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        try {
            currentActivity.startActivityForResult(intent, PICK_FILES_REQUEST_CODE)
        } catch (error: Exception) {
            pendingPickResult = null
            result.error("picker_failed", error.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_FILES_REQUEST_CODE) {
            return false
        }
        val result = pendingPickResult ?: return true
        pendingPickResult = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<Map<String, Any?>>())
            return true
        }

        val uris = mutableListOf<Uri>()
        val clipData = data.clipData
        if (clipData != null) {
            for (index in 0 until clipData.itemCount) {
                clipData.getItemAt(index).uri?.let { uris.add(it) }
            }
        } else {
            data.data?.let { uris.add(it) }
        }

        val flags = data.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION
        val items = uris.map { uri ->
            try {
                context.contentResolver.takePersistableUriPermission(uri, flags)
            } catch (_: Exception) {
                // Some providers grant only transient access. Transfer still works
                // while the app process keeps the permission.
            }
            metadataFor(uri)
        }
        result.success(items)
        return true
    }

    private fun readBytes(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri") ?: ""
        val offset = call.argument<Number>("offset")?.toLong() ?: 0L
        val length = call.argument<Number>("length")?.toInt() ?: 0
        if (uriText.isBlank()) {
            result.error("invalid_uri", "Document uri is empty", null)
            return
        }
        if (offset < 0 || length < 0) {
            result.error("invalid_range", "Document read range is invalid", null)
            return
        }
        ioExecutor.execute {
            try {
                val bytes = readDocumentRange(Uri.parse(uriText), offset, length)
                mainHandler.post { result.success(bytes) }
            } catch (error: Exception) {
                mainHandler.post { result.error("read_failed", error.message, null) }
            }
        }
    }

    /// Opens a document once for a transfer and hands its descriptor to Dart,
    /// which reads it with pread off the main thread and closes it. Only a
    /// descriptor that can be read at any offset is handed over; pipes and
    /// virtual documents answer null and keep going through readBytes.
    private fun openReadDescriptor(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri") ?: ""
        if (uriText.isBlank()) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            val opened = try {
                context.contentResolver.openFileDescriptor(Uri.parse(uriText), "r")
            } catch (_: Exception) {
                null
            }
            val answer = opened?.let { descriptor ->
                try {
                    val size = descriptor.statSize
                    // Throws for a pipe or socket, which cannot seek.
                    Os.lseek(descriptor.fileDescriptor, 0, OsConstants.SEEK_CUR)
                    if (size < 0) {
                        descriptor.close()
                        null
                    } else {
                        mapOf("fd" to descriptor.detachFd(), "size" to size)
                    }
                } catch (_: Exception) {
                    descriptor.close()
                    null
                }
            }
            mainHandler.post { result.success(answer) }
        }
    }

    private fun metadata(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri") ?: ""
        if (uriText.isBlank()) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            try {
                val item = metadataFor(Uri.parse(uriText))
                mainHandler.post { result.success(item) }
            } catch (_: Exception) {
                mainHandler.post { result.success(null) }
            }
        }
    }

    private fun loadThumbnail(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri") ?: ""
        val width = (call.argument<Number>("width")?.toInt() ?: 1200).coerceIn(64, 2400)
        val height = (call.argument<Number>("height")?.toInt() ?: 1200).coerceIn(64, 2400)
        val uri = Uri.parse(uriText)
        if (uri.scheme != "content" && uri.scheme != "file") {
            result.error("invalid_uri", "Thumbnail source must be a local uri", null)
            return
        }
        ioExecutor.execute {
            try {
                val bitmap = createThumbnailOrNull(uri, width, height)
                    // A shared photo keeps a small preview after its staged
                    // copy is released, so the chat can still show it.
                    ?: AndroidSystemSharePreviews.load(context, uri, width, height)
                    ?: throw IllegalStateException("Unable to decode media thumbnail")
                val output = ByteArrayOutputStream()
                val format = if (bitmap.hasAlpha()) {
                    Bitmap.CompressFormat.PNG
                } else {
                    Bitmap.CompressFormat.JPEG
                }
                bitmap.compress(format, 88, output)
                bitmap.recycle()
                mainHandler.post { result.success(output.toByteArray()) }
            } catch (error: Exception) {
                mainHandler.post { result.error("thumbnail_failed", error.message, null) }
            }
        }
    }

    private fun createThumbnailOrNull(uri: Uri, width: Int, height: Int): Bitmap? =
        try {
            MediaThumbnails.create(context, uri, width, height)
        } catch (_: Exception) {
            null
        }

    private fun openDocument(call: MethodCall, result: MethodChannel.Result) {
        val uriText = call.argument<String>("uri") ?: ""
        val uri = Uri.parse(uriText)
        if (uri.scheme != "content") {
            result.success(false)
            return
        }
        result.success(view(uri))
    }

    private fun openFile(call: MethodCall, result: MethodChannel.Result) {
        val uri = localUri(call.argument<String>("path") ?: "")
        result.success(uri != null && view(uri))
    }

    private fun shareDocument(call: MethodCall, result: MethodChannel.Result) {
        val uri = Uri.parse(call.argument<String>("uri") ?: "")
        result.success(uri.scheme == "content" && share(uri))
    }

    private fun shareFile(call: MethodCall, result: MethodChannel.Result) {
        val uri = localUri(call.argument<String>("path") ?: "")
        result.success(uri != null && share(uri))
    }

    // A local file is handed over through [LocalFileProvider], which grants
    // the chosen app this one file; it needs no storage access of its own.
    private fun localUri(path: String): Uri? {
        val file = File(path)
        if (!file.isFile) {
            return null
        }
        return try {
            FileProvider.getUriForFile(context, "${context.packageName}.local_files", file)
        } catch (_: IllegalArgumentException) {
            // Outside the shared storage the provider covers, e.g. a memory card.
            null
        }
    }

    /** The system's share sheet: the file goes on through the app picked there. */
    private fun share(uri: Uri): Boolean = start { grant ->
        val send = Intent(Intent.ACTION_SEND).apply {
            type = context.contentResolver.getType(uri) ?: "*/*"
            putExtra(Intent.EXTRA_STREAM, uri)
            // The sheet previews it, and the grant travels with it.
            clipData = ClipData.newRawUri("", uri)
            if (grant) {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        Intent.createChooser(send, null).apply {
            // Sending it back into Whisper means nothing here.
            putExtra(
                Intent.EXTRA_EXCLUDE_COMPONENTS,
                arrayOf(ComponentName(context, MainActivity::class.java)),
            )
        }
    }

    private fun view(uri: Uri): Boolean = start { grant ->
        Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, context.contentResolver.getType(uri) ?: "*/*")
            if (grant) {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
    }

    private fun start(build: (grant: Boolean) -> Intent): Boolean {
        fun launch(grant: Boolean) {
            val intent = build(grant)
            if (activity == null) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            (activity ?: context).startActivity(intent)
        }
        return try {
            launch(grant = true)
            true
        } catch (_: SecurityException) {
            // A media store entry read through storage access may not be ours
            // to grant; gallery, player and chat apps read the media store anyway.
            try {
                launch(grant = false)
                true
            } catch (_: Exception) {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun readDocumentRange(uri: Uri, offset: Long, length: Int): ByteArray {
        if (length == 0) {
            return ByteArray(0)
        }
        try {
            context.contentResolver.openFileDescriptor(uri, "r").use { descriptor ->
                if (descriptor != null) {
                    FileInputStream(descriptor.fileDescriptor).use { input ->
                        val channel = input.channel
                        channel.position(offset)
                        val output = ByteArray(length)
                        val buffer = ByteBuffer.wrap(output)
                        while (buffer.hasRemaining()) {
                            if (channel.read(buffer) == -1) {
                                break
                            }
                        }
                        return if (buffer.position() == output.size) {
                            output
                        } else {
                            output.copyOf(buffer.position())
                        }
                    }
                }
            }
        } catch (_: Exception) {
            // Pipes and virtual documents may not support seek. Retain a
            // streaming fallback for those providers.
        }
        context.contentResolver.openInputStream(uri).use { input ->
            if (input == null) {
                throw IllegalStateException("Unable to open document stream")
            }
            var remainingOffset = offset
            while (remainingOffset > 0) {
                val skipped = input.skip(remainingOffset)
                if (skipped > 0) {
                    remainingOffset -= skipped
                    continue
                }
                if (input.read() == -1) {
                    return ByteArray(0)
                }
                remainingOffset -= 1
            }

            val output = ByteArrayOutputStream(length)
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            var remaining = length
            while (remaining > 0) {
                val read = input.read(buffer, 0, minOf(buffer.size, remaining))
                if (read == -1) {
                    break
                }
                output.write(buffer, 0, read)
                remaining -= read
            }
            return output.toByteArray()
        }
    }

    private fun metadataFor(uri: Uri): Map<String, Any?> {
        var name = uri.lastPathSegment ?: "document"
        var size: Long? = null
        var lastModified = 0L
        // A provider refuses the whole query for one column it does not have:
        // the media store has no last_modified, and without a size nothing
        // can be sent. So ask again for less. The second number turns each
        // provider's time into milliseconds.
        val modifiedColumns = listOf(
            DocumentsContract.Document.COLUMN_LAST_MODIFIED to 1L,
            MediaStore.MediaColumns.DATE_MODIFIED to 1000L,
            null to 1L
        )
        for ((modifiedColumn, toMillis) in modifiedColumns) {
            try {
                context.contentResolver.query(
                    uri,
                    listOfNotNull(
                        OpenableColumns.DISPLAY_NAME,
                        OpenableColumns.SIZE,
                        modifiedColumn
                    ).toTypedArray(),
                    null,
                    null,
                    null
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                        val modifiedIndex =
                            modifiedColumn?.let(cursor::getColumnIndex) ?: -1
                        if (nameIndex >= 0 && !cursor.isNull(nameIndex)) {
                            name = cursor.getString(nameIndex)
                        }
                        if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) {
                            size = cursor.getLong(sizeIndex)
                        }
                        if (modifiedIndex >= 0 && !cursor.isNull(modifiedIndex)) {
                            lastModified = cursor.getLong(modifiedIndex) * toMillis
                        }
                    }
                }
                break
            } catch (_: Exception) {
                // Not every provider has every column; the uri's last segment
                // stands in for a name when none answers.
            }
        }
        if (size == null) {
            // Some providers give no size column at all; the open file does.
            size = try {
                context.contentResolver.openFileDescriptor(uri, "r")?.use { descriptor ->
                    descriptor.statSize.takeIf { it >= 0 }
                }
            } catch (_: Exception) {
                null
            }
        }
        val mimeType = try {
            context.contentResolver.getType(uri) ?: ""
        } catch (_: Exception) {
            ""
        }
        return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "size" to size,
            "mimeType" to mimeType,
            "lastModified" to lastModified
        )
    }

    companion object {
        private const val PICK_FILES_REQUEST_CODE = 49318
        private const val DEFAULT_BUFFER_SIZE = 64 * 1024
    }
}
