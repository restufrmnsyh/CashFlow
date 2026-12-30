package com.restufrmnsyh.cashflow

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Coordinates zero-permission Android Storage Access Framework "Save As"
 * (ACTION_CREATE_DOCUMENT) and system share (ACTION_SEND via FileProvider)
 * for generated CashFlow Excel (.xlsx) financial recaps.
 */
class ExportFileCoordinator(
    private val activity: Activity,
) {
    companion object {
        private const val TAG = "CashFlowFileExport"
        const val CHANNEL_NAME = "com.restufrmnsyh.cashflow/file_export"
        const val REQ_CREATE_DOCUMENT = 9411
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    init {
        cleanupTempExports()
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveFile" -> handleSaveFile(call, result)
            "shareFile" -> handleShareFile(call, result)
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_CREATE_DOCUMENT) return false
        val result = pendingSaveResult
        val bytes = pendingSaveBytes
        pendingSaveResult = null
        pendingSaveBytes = null

        if (result == null) return true
        if (resultCode != Activity.RESULT_OK || bytes == null) {
            result.success(mapOf("status" to "cancelled"))
            return true
        }

        val uri = data?.data
        if (uri == null) {
            result.success(mapOf("status" to "cancelled"))
            return true
        }

        ioExecutor.execute {
            try {
                val out = activity.contentResolver.openOutputStream(uri, "w")
                    ?: throw IllegalStateException("OutputStream null")
                out.use { stream ->
                    stream.write(bytes)
                    stream.flush()
                }
                activity.runOnUiThread {
                    result.success(mapOf("status" to "saved"))
                }
            } catch (e: Exception) {
                Log.w(TAG, "Save document failed: ${e.javaClass.simpleName}")
                activity.runOnUiThread {
                    result.error(
                        "SAVE_FAILED",
                        "Gagal menyimpan berkas Excel. Coba pilih lokasi penyimpanan lain.",
                        null,
                    )
                }
            }
        }
        return true
    }

    fun dispose() {
        pendingSaveBytes = null
        pendingSaveResult = null
        ioExecutor.shutdown()
    }

    private fun handleSaveFile(call: MethodCall, result: MethodChannel.Result) {
        if (pendingSaveResult != null) {
            result.error("BUSY", "Proses penyimpanan sebelumnya masih berlangsung.", null)
            return
        }
        val fileName = sanitizeFileName(call.argument<String>("fileName") ?: "CashFlow-Rekap.xlsx")
        val mimeType = call.argument<String>("mimeType")
            ?: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null || bytes.isEmpty()) {
            result.error("EMPTY_BYTES", "Data berkas Excel kosong.", null)
            return
        }

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        pendingSaveResult = result
        pendingSaveBytes = bytes
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_CREATE_DOCUMENT)
        } catch (e: Exception) {
            Log.w(TAG, "Create document launch failed: ${e.javaClass.simpleName}")
            pendingSaveResult = null
            pendingSaveBytes = null
            result.error(
                "SAVE_LAUNCH_FAILED",
                "Tidak dapat membuka pemilih lokasi penyimpanan.",
                null,
            )
        }
    }

    private fun handleShareFile(call: MethodCall, result: MethodChannel.Result) {
        val fileName = sanitizeFileName(call.argument<String>("fileName") ?: "CashFlow-Rekap.xlsx")
        val mimeType = call.argument<String>("mimeType")
            ?: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null || bytes.isEmpty()) {
            result.error("EMPTY_BYTES", "Data berkas Excel kosong.", null)
            return
        }

        ioExecutor.execute {
            try {
                cleanupTempExports()
                val dir = File(activity.cacheDir, "exports").apply { mkdirs() }
                val outFile = File(dir, fileName)
                outFile.writeBytes(bytes)
                val authority = "${activity.packageName}.receiptfileprovider"
                val contentUri = FileProvider.getUriForFile(activity, authority, outFile)

                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = mimeType
                    putExtra(Intent.EXTRA_STREAM, contentUri)
                    putExtra(Intent.EXTRA_SUBJECT, fileName)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    clipData = ClipData.newRawUri(fileName, contentUri)
                }
                val chooser = Intent.createChooser(sendIntent, "Bagikan rekap Excel")
                activity.runOnUiThread {
                    try {
                        activity.startActivity(chooser)
                        result.success(mapOf("status" to "shared"))
                    } catch (e: Exception) {
                        Log.w(TAG, "Share launch failed: ${e.javaClass.simpleName}")
                        result.error(
                            "SHARE_FAILED",
                            "Tidak ada aplikasi yang dapat menerima berkas Excel.",
                            null,
                        )
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "Share prep failed: ${e.javaClass.simpleName}")
                activity.runOnUiThread {
                    result.error(
                        "SHARE_PREP_FAILED",
                        "Gagal menyiapkan berkas Excel untuk dibagikan.",
                        null,
                    )
                }
            }
        }
    }

    private fun sanitizeFileName(raw: String): String {
        val cleaned = raw.replace(Regex("[^A-Za-z0-9._-]"), "_")
        return if (cleaned.endsWith(".xlsx", ignoreCase = true)) cleaned else "$cleaned.xlsx"
    }

    private fun cleanupTempExports() {
        val dir = File(activity.cacheDir, "exports")
        if (dir.isDirectory) {
            dir.listFiles()?.forEach { file ->
                try {
                    file.delete()
                } catch (_: Exception) {
                }
            }
        }
    }
}
