package com.zvolinskiypvzozon.mobile_ipsc_designer_app

import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val channelName = "pdf_saver"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "savePdf" -> {
                    val bytes = call.argument<ByteArray>("bytes") ?: run {
                        result.error("invalid_args", "bytes is required", null)
                        return@setMethodCallHandler
                    }
                    val filename = call.argument<String>("filename") ?: "stage.pdf"
                    try {
                        val uri = saveToDownloads(bytes, filename)
                        result.success(uri.toString())
                        return@setMethodCallHandler
                    } catch (e: IOException) {
                        result.error("io_error", e.message, null)
                        return@setMethodCallHandler
                    } catch (e: IllegalStateException) {
                        result.error("state_error", e.message, null)
                        return@setMethodCallHandler
                    } catch (e: Exception) {
                        result.error("unknown_error", e.message, null)
                        return@setMethodCallHandler
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Throws(IOException::class, IllegalStateException::class)
    private fun saveToDownloads(bytes: ByteArray, filename: String): Uri {
        val resolver = applicationContext.contentResolver
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Downloads.EXTERNAL_CONTENT_URI
        } else {
            MediaStore.Files.getContentUri("external")
        }

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, filename)
            put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
        }

        val uri = resolver.insert(collection, values)
            ?: throw IOException("MediaStore returned null URI")

        try {
            resolver.openOutputStream(uri)?.use { stream ->
                stream.write(bytes)
                stream.flush()
            } ?: throw IOException("Could not open output stream for $uri")
        } catch (e: IOException) {
            resolver.delete(uri, null, null)
            throw e
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
        return uri
    }
}
