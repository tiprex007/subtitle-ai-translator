package com.subtitleai.subtitle_ai_translator

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val channel = "subtitle_ai_translator/files"
    private val saveRequestCode = 4711

    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel)
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveSrt" -> {
                val name = call.argument<String>("name") ?: "translated.srt"
                val content = call.argument<String>("content") ?: ""
                if (!startSaveDialog(name, content, result)) {
                    result.success(null)
                }
            }
            "shareSrt" -> {
                val name = call.argument<String>("name") ?: "translated.srt"
                val content = call.argument<String>("content") ?: ""
                shareSrt(name, content, result)
            }
            else -> result.notImplemented()
        }
    }

    /** Opens the Android Storage Access Framework "save as" dialog. */
    private fun startSaveDialog(
        name: String,
        content: String,
        result: MethodChannel.Result,
    ): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/x-subrip"
                putExtra(Intent.EXTRA_TITLE, name)
            }
            pendingSaveResult = result
            pendingSaveContent = content
            startActivityForResult(intent, saveRequestCode)
            true
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != saveRequestCode) return
        val result = pendingSaveResult
        val content = pendingSaveContent
        pendingSaveResult = null
        pendingSaveContent = null
        if (resultCode != RESULT_OK) {
            result?.success(null)
            return
        }
        val uri = data?.data
        if (uri == null || content == null) {
            result?.success(null)
            return
        }
        try {
            contentResolver.openOutputStream(uri)?.use { out ->
                out.write(content.toByteArray(Charsets.UTF_8))
            }
            result?.success(uri.toString())
        } catch (e: Exception) {
            result?.error("SAVE_FAILED", e.message, null)
        }
    }

    /** Writes the subtitle to a cache file and opens the Android share sheet. */
    private fun shareSrt(
        name: String,
        content: String,
        result: MethodChannel.Result,
    ) {
        try {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val file = File(dir, sanitize(name))
            FileOutputStream(file).use { it.write(content.toByteArray(Charsets.UTF_8)) }
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "*/*"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TITLE, name)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, name))
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_FAILED", e.message, null)
        }
    }

    private fun sanitize(name: String): String {
        val clean = name.replace(Regex("[^A-Za-z0-9._\\- ]"), "_")
        return clean.ifBlank { "translated.srt" }
    }
}
