package com.kodebineri.rusasql

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Shares a downloaded export without a second copy.
 *
 * The export is streamed by Dart into `<cache>/rusa_export/<stamp>/<file>` and
 * handed to the system chooser from there through this app's `FileProvider`
 * (see `res/xml/export_file_paths.xml`). `share_plus` is not used for this file
 * because it copies anything outside its own `cache/share_plus` folder — a full
 * second write of the export — and rejects files that are already inside it.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "rusa/export_share"
        private const val PROVIDER_SUFFIX = ".export_provider"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareExportFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("invalid_path", "No export file was given.", null)
                            return@setMethodCallHandler
                        }
                        val file = File(path)
                        if (!file.isFile) {
                            result.error(
                                "missing_file",
                                "The export file no longer exists.",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        try {
                            val uri = FileProvider.getUriForFile(
                                this,
                                packageName + PROVIDER_SUFFIX,
                                file,
                            )
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = call.argument<String>("mimeType")
                                    ?: "application/octet-stream"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val chooser = Intent.createChooser(
                                send,
                                call.argument<String>("title") ?: "Export",
                            )
                            // The receiving app needs the read grant as well.
                            chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            startActivity(chooser)
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("share_failed", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
