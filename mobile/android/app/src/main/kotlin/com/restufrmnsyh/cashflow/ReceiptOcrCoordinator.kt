package com.restufrmnsyh.cashflow

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Log
import androidx.core.content.FileProvider
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Coordinates zero-permission system camera capture, Android Photo Picker,
 * incoming ACTION_SEND image sharing, and offline on-device ML Kit OCR.
 *
 * Uses Android's modern ImageDecoder (API 28+, ALLOCATOR_SOFTWARE) with a
 * ContentResolver/BitmapFactory fallback instead of deprecated
 * InputImage.fromFilePath so Android 13-16 Photo Picker, HEIC/WebP, and
 * cross-app ACTION_SEND content:// URIs decode reliably without storage
 * permissions.
 *
 * Temporary camera captures live exclusively inside cacheDir/receipt_scan and
 * are deleted immediately after OCR completes or cancels.
 */
class ReceiptOcrCoordinator(
    private val activity: Activity,
    private val channel: MethodChannel,
) {
    companion object {
        private const val TAG = "CashFlowReceiptOcr"
        const val CHANNEL_NAME = "com.restufrmnsyh.cashflow/receipt_ocr"
        const val REQ_CAMERA_CAPTURE = 9401
        const val REQ_GALLERY_PICK = 9402
        private const val MAX_IMAGE_DIMENSION = 2560
    }

    private val recognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }
    private val decodeExecutor = Executors.newSingleThreadExecutor()

    private var pendingMethodResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null
    private var pendingSharedUri: Uri? = null

    init {
        cleanupTempCaptures()
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "captureCamera" -> startCameraCapture(result)
            "pickGallery" -> startGalleryPicker(result)
            "consumePendingSharedImage" -> consumePendingSharedImage(result)
            else -> result.notImplemented()
        }
    }

    fun handleIncomingIntent(intent: Intent?, isWarmIntent: Boolean) {
        if (intent == null) return
        if (intent.action != Intent.ACTION_SEND) return
        val mime = intent.type ?: return
        if (!mime.startsWith("image/")) return

        val uri = extractSharedStreamUri(intent) ?: return
        if (isWarmIntent) {
            runOcrOnUri(
                uri = uri,
                source = "sharedImage",
                onSuccess = { payload ->
                    activity.runOnUiThread {
                        channel.invokeMethod("onSharedOcrResult", payload)
                    }
                },
                onError = { code, message ->
                    activity.runOnUiThread {
                        channel.invokeMethod(
                            "onSharedOcrError",
                            mapOf("code" to code, "message" to message),
                        )
                    }
                },
            )
        } else {
            pendingSharedUri = uri
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_CAMERA_CAPTURE && requestCode != REQ_GALLERY_PICK) {
            return false
        }
        val result = pendingMethodResult
        pendingMethodResult = null
        if (result == null) {
            deletePendingCameraFile()
            return true
        }

        if (resultCode != Activity.RESULT_OK) {
            deletePendingCameraFile()
            result.success(mapOf("status" to "cancelled"))
            return true
        }

        if (requestCode == REQ_CAMERA_CAPTURE) {
            val filePath = data?.getStringExtra(ReceiptCameraActivity.EXTRA_FILE_PATH)
            val scanSource = data?.getStringExtra(ReceiptCameraActivity.EXTRA_SOURCE) ?: "camera"
            val tempFile = if (!filePath.isNullOrBlank()) File(filePath) else pendingCameraFile
            pendingCameraFile = null
            if (tempFile == null || !tempFile.exists() || tempFile.length() == 0L) {
                tempFile?.delete()
                result.error("CAPTURE_EMPTY", "Foto struk tidak tersimpan. Coba ambil foto lagi.", null)
                return true
            }
            val fileUri = Uri.fromFile(tempFile)
            runOcrOnUri(
                uri = fileUri,
                source = scanSource,
                onCompleteCleanup = { tempFile.delete() },
                onSuccess = { payload -> activity.runOnUiThread { result.success(payload) } },
                onError = { code, message -> activity.runOnUiThread { result.error(code, message, null) } },
            )
            return true
        }

        // Gallery / Photo Picker result (supports both data.data and ClipData)
        val uri = data?.data ?: data?.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
        if (uri == null) {
            result.success(mapOf("status" to "cancelled"))
            return true
        }
        runOcrOnUri(
            uri = uri,
            source = "gallery",
            onSuccess = { payload -> activity.runOnUiThread { result.success(payload) } },
            onError = { code, message -> activity.runOnUiThread { result.error(code, message, null) } },
        )
        return true
    }

    fun dispose() {
        deletePendingCameraFile()
        cleanupTempCaptures()
        decodeExecutor.shutdown()
        try {
            recognizer.close()
        } catch (_: Exception) {
            // Safe best-effort cleanup on activity destroy.
        }
    }

    private fun startCameraCapture(result: MethodChannel.Result) {
        if (pendingMethodResult != null) {
            result.error("BUSY", "Pemindaian sebelumnya masih berlangsung.", null)
            return
        }
        val scannerIntent = Intent(activity, ReceiptCameraActivity::class.java)
        pendingMethodResult = result
        pendingCameraFile = null
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(scannerIntent, REQ_CAMERA_CAPTURE)
        } catch (e: Exception) {
            Log.w(TAG, "In-app camera scanner launch failed: ${e.javaClass.simpleName}")
            pendingMethodResult = null
            result.error("CAMERA_LAUNCH_FAILED", "Tidak dapat membuka kamera pemindai.", null)
        }
    }

    private fun startGalleryPicker(result: MethodChannel.Result) {
        if (pendingMethodResult != null) {
            result.error("BUSY", "Pemindaian sebelumnya masih berlangsung.", null)
            return
        }
        val pickIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                type = "image/*"
            }
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }
        }
        pendingMethodResult = result
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(pickIntent, REQ_GALLERY_PICK)
        } catch (e: Exception) {
            Log.w(TAG, "Gallery launch failed: ${e.javaClass.simpleName}")
            pendingMethodResult = null
            result.error("GALLERY_LAUNCH_FAILED", "Tidak dapat membuka pemilih gambar.", null)
        }
    }

    private fun consumePendingSharedImage(result: MethodChannel.Result) {
        val uri = pendingSharedUri
        pendingSharedUri = null
        if (uri == null) {
            result.success(null)
            return
        }
        runOcrOnUri(
            uri = uri,
            source = "sharedImage",
            onSuccess = { payload -> activity.runOnUiThread { result.success(payload) } },
            onError = { code, message -> activity.runOnUiThread { result.error(code, message, null) } },
        )
    }

    private fun runOcrOnUri(
        uri: Uri,
        source: String,
        onCompleteCleanup: (() -> Unit)? = null,
        onSuccess: (Map<String, Any>) -> Unit,
        onError: (String, String) -> Unit,
    ) {
        decodeExecutor.execute {
            val bitmap = try {
                decodeSoftwareBitmap(uri)
            } catch (e: Exception) {
                Log.w(TAG, "Bitmap decode failed ($source): ${e.javaClass.simpleName}: ${e.message}")
                null
            }

            if (bitmap == null) {
                onCompleteCleanup?.invoke()
                onError(
                    "IMAGE_READ_FAILED",
                    "Gambar bukti bayar tidak dapat dibaca. Coba pilih ulang atau ambil foto baru.",
                )
                return@execute
            }

            try {
                val image = InputImage.fromBitmap(bitmap, 0)
                recognizer.process(image)
                    .addOnSuccessListener { visionText ->
                        val orderedLines = reconstructVisualRows(visionText)
                        val reconstructedRaw = if (orderedLines.isNotEmpty()) {
                            orderedLines.joinToString("\n")
                        } else {
                            visionText.text
                        }
                        val payload = mapOf<String, Any>(
                            "status" to "ok",
                            "source" to source,
                            "rawText" to reconstructedRaw,
                            "lines" to orderedLines,
                        )
                        onSuccess(payload)
                    }
                    .addOnFailureListener { e ->
                        Log.w(TAG, "ML Kit OCR failed ($source): ${e.javaClass.simpleName}")
                        onError(
                            "OCR_FAILED",
                            "Gagal membaca teks dari gambar. Pastikan tulisan terlihat jelas.",
                        )
                    }
                    .addOnCompleteListener {
                        if (!bitmap.isRecycled) {
                            bitmap.recycle()
                        }
                        onCompleteCleanup?.invoke()
                    }
            } catch (t: Throwable) {
                Log.e(TAG, "Unexpected OCR error ($source): ${t.javaClass.simpleName}: ${t.message}")
                if (!bitmap.isRecycled) {
                    bitmap.recycle()
                }
                onCompleteCleanup?.invoke()
                onError(
                    "OCR_FAILED",
                    "Gagal memproses bukti bayar secara lokal. Coba lagi.",
                )
            }
        }
    }

    /**
     * Reconstructs visual top-to-bottom rows from ML Kit [Text] blocks so
     * two-column thermal receipts (left label block + right amount block, e.g.
     * "Grand Total :" | "28.500") are merged onto the same line left-to-right.
     */
    private fun reconstructVisualRows(visionText: Text): List<String> {
        data class PositionedLine(
            val text: String,
            val left: Int,
            val top: Int,
            val bottom: Int,
        ) {
            val height: Int get() = max(1, bottom - top)
            val centerY: Float get() = (top + bottom) / 2f
        }

        val positioned = mutableListOf<PositionedLine>()
        val unboxed = mutableListOf<String>()

        for (block in visionText.textBlocks) {
            for (line in block.lines) {
                val trimmed = line.text.trim()
                if (trimmed.isEmpty()) continue
                val box = line.boundingBox
                if (box != null && box.height() > 0) {
                    positioned.add(
                        PositionedLine(
                            text = trimmed,
                            left = box.left,
                            top = box.top,
                            bottom = box.bottom,
                        ),
                    )
                } else {
                    unboxed.add(trimmed)
                }
            }
        }

        if (positioned.isEmpty()) return unboxed

        positioned.sortWith(compareBy<PositionedLine>({ it.centerY }, { it.left }))

        data class VisualRow(
            val items: MutableList<PositionedLine>,
            var avgCenterY: Float,
            var avgHeight: Float,
        )

        val rows = mutableListOf<VisualRow>()
        for (item in positioned) {
            var matchedRow: VisualRow? = null
            var bestDist = Float.MAX_VALUE
            val startIdx = max(0, rows.size - 4)
            for (idx in startIdx until rows.size) {
                val row = rows[idx]
                val refHeight = min(row.avgHeight, item.height.toFloat())
                val dy = abs(item.centerY - row.avgCenterY)
                val hasOverlap = row.items.any { existing ->
                    val overlap = min(existing.bottom, item.bottom) - max(existing.top, item.top)
                    val minH = min(existing.height, item.height).toFloat()
                    overlap >= minH * 0.35f
                }
                if ((dy <= refHeight * 0.65f || hasOverlap) && dy < bestDist) {
                    val sameColumnStacked = row.items.any { existing ->
                        val sameXBand = abs(existing.left - item.left) < refHeight * 1.5f
                        val overlap = min(existing.bottom, item.bottom) - max(existing.top, item.top)
                        sameXBand && overlap < min(existing.height, item.height) * 0.25f
                    }
                    if (!sameColumnStacked) {
                        bestDist = dy
                        matchedRow = row
                    }
                }
            }

            if (matchedRow != null) {
                matchedRow.items.add(item)
                val count = matchedRow.items.size.toFloat()
                matchedRow.avgCenterY =
                    matchedRow.items.sumOf { it.centerY.toDouble() }.toFloat() / count
                matchedRow.avgHeight =
                    matchedRow.items.sumOf { it.height.toDouble() }.toFloat() / count
            } else {
                rows.add(
                    VisualRow(
                        items = mutableListOf(item),
                        avgCenterY = item.centerY,
                        avgHeight = item.height.toFloat(),
                    ),
                )
            }
        }

        rows.sortBy { it.avgCenterY }
        val result = ArrayList<String>(rows.size + unboxed.size)
        for (row in rows) {
            row.items.sortBy { it.left }
            result.add(row.items.joinToString(" ") { it.text })
        }
        result.addAll(unboxed)
        return result
    }

    private fun decodeSoftwareBitmap(uri: Uri): Bitmap? {
        // Prefer Android ImageDecoder (API 28+): handles EXIF orientation,
        // Android 13-16 Photo Picker content:// URIs, PNG, JPEG, WebP, and HEIC.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val source = if (uri.scheme == "file" && uri.path != null) {
                    ImageDecoder.createSource(File(uri.path!!))
                } else {
                    ImageDecoder.createSource(activity.contentResolver, uri)
                }
                return ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                    // ML Kit requires software-backed bitmaps (never HARDWARE).
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    decoder.isMutableRequired = false
                    val maxDim = max(info.size.width, info.size.height)
                    if (maxDim > MAX_IMAGE_DIMENSION) {
                        val sample = (maxDim + MAX_IMAGE_DIMENSION - 1) / MAX_IMAGE_DIMENSION
                        decoder.setTargetSampleSize(sample)
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "ImageDecoder fallback triggered: ${e.javaClass.simpleName}: ${e.message}")
            }
        }

        // Fallback via ContentResolver InputStream + BitmapFactory (API 24-27 or quirky URIs).
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        activity.contentResolver.openInputStream(uri)?.use { stream ->
            BitmapFactory.decodeStream(stream, null, boundsOpts)
        }
        val maxDim = max(boundsOpts.outWidth, boundsOpts.outHeight)
        var inSampleSize = 1
        while (maxDim / inSampleSize > MAX_IMAGE_DIMENSION) {
            inSampleSize *= 2
        }
        val decodeOpts = BitmapFactory.Options().apply {
            this.inSampleSize = inSampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return activity.contentResolver.openInputStream(uri)?.use { stream ->
            BitmapFactory.decodeStream(stream, null, decodeOpts)
        }
    }

    @Suppress("DEPRECATION")
    private fun extractSharedStreamUri(intent: Intent): Uri? {
        val streamUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        if (streamUri != null) return streamUri
        return intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
    }

    private fun deletePendingCameraFile() {
        pendingCameraFile?.let {
            if (it.exists()) it.delete()
        }
        pendingCameraFile = null
    }

    private fun cleanupTempCaptures() {
        val tempDir = File(activity.cacheDir, "receipt_scan")
        if (tempDir.isDirectory) {
            tempDir.listFiles()?.forEach { file ->
                try {
                    file.delete()
                } catch (_: Exception) {
                }
            }
        }
    }
}
