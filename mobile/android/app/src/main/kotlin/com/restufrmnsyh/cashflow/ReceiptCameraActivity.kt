package com.restufrmnsyh.cashflow

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.SurfaceTexture
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.MeteringRectangle
import android.media.ImageReader
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.util.Size
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * E-wallet-style fullscreen native Camera2 receipt scanner with:
 * - Instant live preview + receipt framing guide + tap-to-focus
 * - Flashlight / torch toggle (hidden automatically if device lacks flash)
 * - In-camera Gallery picker (Android Photo Picker / ACTION_OPEN_DOCUMENT; zero storage permission)
 * - Graceful permission-denied fallback with direct Gallery access
 *
 * All temporary captured/picked files live exclusively inside `cacheDir/receipt_scan/`
 * and are deleted immediately by [ReceiptOcrCoordinator] after on-device ML Kit OCR.
 */
class ReceiptCameraActivity : Activity() {
    companion object {
        private const val TAG = "CashFlowCameraScanner"
        private const val REQ_CAMERA_PERMISSION = 9501
        private const val REQ_GALLERY_PICK = 9502
        const val EXTRA_SOURCE = "cashflow_scan_source"
        const val EXTRA_FILE_PATH = "cashflow_scan_file_path"

        private val BRAND_INDIGO = Color.parseColor("#3734A8")
        private val BRAND_MINT = Color.parseColor("#65D6AF")
        private val DARK_CARD = Color.parseColor("#181B2C")
        private val DARK_BORDER = Color.parseColor("#2B3048")
    }

    private lateinit var textureView: TextureView
    private lateinit var overlayView: ReceiptViewfinderOverlay
    private lateinit var topBar: FrameLayout
    private lateinit var bottomBar: LinearLayout
    private lateinit var flashButton: ScannerIconButton
    private lateinit var galleryButton: ScannerIconButton
    private lateinit var shutterButton: ShutterButtonView
    private lateinit var shutterSpinner: ProgressBar
    private lateinit var permissionPanel: LinearLayout

    private var cameraThread: HandlerThread? = null
    private var cameraHandler: Handler? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var cameraId: String? = null
    private var sensorOrientation: Int = 90
    private var hasFlashUnit: Boolean = false
    private var sensorActiveRect: Rect? = null
    private var maxAfRegions: Int = 0
    private var supportedAfModes: IntArray = IntArray(0)
    private var previewSize: Size = Size(1280, 720)
    private var captureSize: Size = Size(1920, 1080)

    private var cameraDevice: CameraDevice? = null
    private var captureSession: CameraCaptureSession? = null
    private var previewRequestBuilder: CaptureRequest.Builder? = null
    private var imageReader: ImageReader? = null

    @Volatile
    private var torchEnabled: Boolean = false

    @Volatile
    private var isCapturing: Boolean = false

    private var permissionRequestedOnce: Boolean = false
    private var pickingGallery: Boolean = false

    private val surfaceListener = object : TextureView.SurfaceTextureListener {
        override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) {
            if (hasCameraPermission()) {
                openCamera(width, height)
            }
        }

        override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) {
            configureTransform(width, height)
        }

        override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean = true

        override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        }

        buildUi()
        resolveBackCamera()
        flashButton.visibility = if (hasFlashUnit) View.VISIBLE else View.INVISIBLE
    }

    override fun onResume() {
        super.onResume()
        startCameraThread()
        if (hasCameraPermission()) {
            permissionPanel.visibility = View.GONE
            if (textureView.isAvailable) {
                openCamera(textureView.width, textureView.height)
            } else {
                textureView.surfaceTextureListener = surfaceListener
            }
        } else if (!permissionRequestedOnce && !pickingGallery) {
            permissionRequestedOnce = true
            requestPermissions(arrayOf(Manifest.permission.CAMERA), REQ_CAMERA_PERMISSION)
        } else if (!pickingGallery) {
            showPermissionFallback()
        }
    }

    override fun onPause() {
        closeCamera()
        stopCameraThread()
        super.onPause()
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_CAMERA_PERMISSION) return
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            permissionPanel.visibility = View.GONE
            if (textureView.isAvailable) {
                openCamera(textureView.width, textureView.height)
            } else {
                textureView.surfaceTextureListener = surfaceListener
            }
        } else {
            showPermissionFallback()
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_GALLERY_PICK) return
        pickingGallery = false

        if (resultCode != RESULT_OK) return
        val uri = data?.data ?: data?.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
        if (uri == null) return

        isCapturing = true
        shutterSpinner.visibility = View.VISIBLE
        ioExecutor.execute {
            val copied = copyUriToTempFile(uri)
            runOnUiThread {
                if (copied != null) {
                    finishWithFile(source = "gallery", file = copied)
                } else {
                    isCapturing = false
                    shutterSpinner.visibility = View.GONE
                    Toast.makeText(
                        this,
                        "Gambar dari galeri tidak dapat dibaca. Coba pilih ulang.",
                        Toast.LENGTH_SHORT,
                    ).show()
                }
            }
        }
    }

    private fun buildUi() {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }

        // 1. Live camera preview
        textureView = TextureView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            setOnTouchListener { _, event ->
                if (event.action == MotionEvent.ACTION_UP && !isCapturing && hasCameraPermission()) {
                    overlayView.showFocusIndicator(event.x, event.y)
                    triggerTapToFocus(event.x, event.y)
                    true
                } else {
                    event.action == MotionEvent.ACTION_DOWN
                }
            }
        }
        root.addView(textureView)

        // 2. Viewfinder scrim + corner brackets + hint pill + focus ring
        overlayView = ReceiptViewfinderOverlay(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }
        root.addView(overlayView)

        // 3. Top bar: Close (left), Title (center), Flashlight (right)
        topBar = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP,
            )
            setPadding(dp(16), dp(16), dp(16), dp(12))
        }

        val closeButton = ScannerIconButton(this, ScannerIconButton.Kind.CLOSE).apply {
            contentDescription = "Tutup kamera"
            layoutParams = FrameLayout.LayoutParams(dp(48), dp(48), Gravity.START or Gravity.CENTER_VERTICAL)
            setOnClickListener {
                setResult(RESULT_CANCELED)
                finish()
            }
        }
        topBar.addView(closeButton)

        val titleView = TextView(this).apply {
            text = "Pindai Bukti Bayar"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            )
        }
        topBar.addView(titleView)

        flashButton = ScannerIconButton(this, ScannerIconButton.Kind.FLASH_OFF).apply {
            contentDescription = "Nyalakan senter"
            layoutParams = FrameLayout.LayoutParams(dp(48), dp(48), Gravity.END or Gravity.CENTER_VERTICAL)
            setOnClickListener { toggleTorch() }
        }
        topBar.addView(flashButton)
        root.addView(topBar)

        // 4. Bottom control bar: Galeri (left), Shutter (center), symmetric spacer (right)
        bottomBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM,
            )
            setPadding(dp(24), dp(16), dp(24), dp(28))
        }

        val galleryCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            isClickable = true
            isFocusable = true
            contentDescription = "Pilih foto dari galeri"
            setOnClickListener { launchGalleryPicker() }
        }
        galleryButton = ScannerIconButton(this, ScannerIconButton.Kind.GALLERY).apply {
            layoutParams = LinearLayout.LayoutParams(dp(52), dp(52))
            isClickable = false
        }
        val galleryLabel = TextView(this).apply {
            text = "Galeri"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            gravity = Gravity.CENTER_HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
            setPadding(0, dp(6), 0, 0)
        }
        galleryCol.addView(galleryButton)
        galleryCol.addView(galleryLabel)
        bottomBar.addView(galleryCol)

        val shutterContainer = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(80), dp(80))
        }
        shutterButton = ShutterButtonView(this).apply {
            contentDescription = "Ambil foto struk"
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            setOnClickListener { captureStillPhoto() }
        }
        shutterSpinner = ProgressBar(this).apply {
            visibility = View.GONE
            isIndeterminate = true
            layoutParams = FrameLayout.LayoutParams(dp(34), dp(34), Gravity.CENTER)
        }
        shutterContainer.addView(shutterButton)
        shutterContainer.addView(shutterSpinner)
        bottomBar.addView(shutterContainer)

        val rightSpacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, dp(1), 1f)
        }
        bottomBar.addView(rightSpacer)
        root.addView(bottomBar)

        // 5. Permission denied fallback card (hidden unless denied)
        permissionPanel = buildPermissionFallbackCard()
        permissionPanel.visibility = View.GONE
        root.addView(permissionPanel)

        // Safe status bar & navigation bar insets for Android 15/16 edge-to-edge.
        root.setOnApplyWindowInsetsListener { _, insets ->
            val topInset: Int
            val bottomInset: Int
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val sys = insets.getInsets(WindowInsets.Type.systemBars())
                topInset = sys.top
                bottomInset = sys.bottom
            } else {
                @Suppress("DEPRECATION")
                topInset = insets.systemWindowInsetTop
                @Suppress("DEPRECATION")
                bottomInset = insets.systemWindowInsetBottom
            }
            topBar.setPadding(dp(16), topInset + dp(12), dp(16), dp(12))
            bottomBar.setPadding(dp(24), dp(16), dp(24), bottomInset + dp(24))
            insets
        }

        setContentView(root)
    }

    private fun buildPermissionFallbackCard(): LinearLayout {
        val outer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#E60F1220"))
            setPadding(dp(28), dp(28), dp(28), dp(28))
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(24))
            background = GradientDrawable().apply {
                setColor(DARK_CARD)
                cornerRadius = dp(18).toFloat()
                setStroke(dp(1), DARK_BORDER)
            }
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
        }

        val title = TextView(this).apply {
            text = "Izin kamera diperlukan"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
        }
        val body = TextView(this).apply {
            text = "Aktifkan izin kamera untuk memindai struk langsung dengan senter, atau pilih bukti bayar dari galeri tanpa izin penyimpanan."
            setTextColor(Color.parseColor("#B6BCD4"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(0, dp(8), 0, dp(20))
        }

        val allowBtn = TextView(this).apply {
            text = "Izinkan Kamera"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            gravity = Gravity.CENTER
            minHeight = dp(48)
            background = GradientDrawable().apply {
                setColor(BRAND_INDIGO)
                cornerRadius = dp(12).toFloat()
            }
            setOnClickListener {
                if (shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) {
                    requestPermissions(arrayOf(Manifest.permission.CAMERA), REQ_CAMERA_PERMISSION)
                } else {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    )
                    startActivity(intent)
                }
            }
        }

        val galleryAltBtn = TextView(this).apply {
            text = "Pilih dari Galeri"
            setTextColor(BRAND_MINT)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            gravity = Gravity.CENTER
            minHeight = dp(48)
            val lp = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
            lp.topMargin = dp(10)
            layoutParams = lp
            background = GradientDrawable().apply {
                setColor(Color.TRANSPARENT)
                cornerRadius = dp(12).toFloat()
                setStroke(dp(1), BRAND_MINT)
            }
            setOnClickListener { launchGalleryPicker() }
        }

        val closeAltBtn = TextView(this).apply {
            text = "Tutup"
            setTextColor(Color.parseColor("#9DA4BF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            gravity = Gravity.CENTER
            minHeight = dp(48)
            val lp = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
            lp.topMargin = dp(6)
            layoutParams = lp
            setOnClickListener {
                setResult(RESULT_CANCELED)
                finish()
            }
        }

        card.addView(title)
        card.addView(body)
        card.addView(allowBtn)
        card.addView(galleryAltBtn)
        card.addView(closeAltBtn)
        outer.addView(card)
        return outer
    }

    private fun showPermissionFallback() {
        permissionPanel.visibility = View.VISIBLE
    }

    private fun hasCameraPermission(): Boolean =
        checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun resolveBackCamera() {
        val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        try {
            var chosenId: String? = null
            for (id in manager.cameraIdList) {
                val chars = manager.getCameraCharacteristics(id)
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                if (facing == CameraCharacteristics.LENS_FACING_BACK) {
                    chosenId = id
                    break
                }
                if (chosenId == null) chosenId = id
            }
            cameraId = chosenId
            if (chosenId != null) {
                val chars = manager.getCameraCharacteristics(chosenId)
                sensorOrientation = chars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
                hasFlashUnit = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                sensorActiveRect = chars.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE)
                maxAfRegions = chars.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AF) ?: 0
                supportedAfModes = chars.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES) ?: IntArray(0)
                val map = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
                if (map != null) {
                    val jpegSizes = map.getOutputSizes(ImageFormat.JPEG) ?: emptyArray()
                    captureSize = chooseBestSize(jpegSizes, maxDim = 2560, targetRatio = 4.0 / 3.0)
                    val previewSizes = map.getOutputSizes(SurfaceTexture::class.java) ?: emptyArray()
                    val captureRatio = captureSize.width.toDouble() / max(1, captureSize.height).toDouble()
                    previewSize = chooseBestSize(previewSizes, maxDim = 1920, targetRatio = captureRatio)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Camera discovery failed: ${e.javaClass.simpleName}")
        }
    }

    private fun chooseBestSize(sizes: Array<Size>, maxDim: Int, targetRatio: Double): Size {
        if (sizes.isEmpty()) return Size(1920, 1080)
        val bounded = sizes.filter { max(it.width, it.height) <= maxDim && min(it.width, it.height) >= 480 }
        val pool = if (bounded.isNotEmpty()) bounded else sizes.toList()
        return pool.sortedWith(
            compareBy<Size>(
                { abs((it.width.toDouble() / max(1, it.height)) - targetRatio) },
                { -(it.width.toLong() * it.height.toLong()) },
            ),
        ).first()
    }

    private fun openCamera(viewWidth: Int, viewHeight: Int) {
        val id = cameraId
        if (id == null) {
            Toast.makeText(this, "Kamera tidak tersedia. Gunakan Galeri.", Toast.LENGTH_SHORT).show()
            return
        }
        if (cameraDevice != null) return
        configureTransform(viewWidth, viewHeight)

        val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        try {
            if (!hasCameraPermission()) return
            manager.openCamera(
                id,
                object : CameraDevice.StateCallback() {
                    override fun onOpened(camera: CameraDevice) {
                        cameraDevice = camera
                        createPreviewSession()
                    }

                    override fun onDisconnected(camera: CameraDevice) {
                        camera.close()
                        cameraDevice = null
                    }

                    override fun onError(camera: CameraDevice, error: Int) {
                        Log.w(TAG, "CameraDevice error=$error")
                        camera.close()
                        cameraDevice = null
                    }
                },
                cameraHandler,
            )
        } catch (e: SecurityException) {
            showPermissionFallback()
        } catch (e: Exception) {
            Log.w(TAG, "openCamera failed: ${e.javaClass.simpleName}")
        }
    }

    private fun createPreviewSession() {
        val device = cameraDevice ?: return
        val surfaceTexture = textureView.surfaceTexture ?: return
        surfaceTexture.setDefaultBufferSize(previewSize.width, previewSize.height)
        val previewSurface = Surface(surfaceTexture)

        imageReader?.close()
        val reader = ImageReader.newInstance(
            captureSize.width,
            captureSize.height,
            ImageFormat.JPEG,
            2,
        )
        reader.setOnImageAvailableListener({ r ->
            val image = r.acquireLatestImage() ?: return@setOnImageAvailableListener
            try {
                val buffer = image.planes[0].buffer
                val bytes = ByteArray(buffer.remaining())
                buffer.get(bytes)
                val outFile = writeTempCaptureBytes(bytes)
                runOnUiThread {
                    if (outFile != null) {
                        finishWithFile(source = "camera", file = outFile)
                    } else {
                        isCapturing = false
                        shutterSpinner.visibility = View.GONE
                        Toast.makeText(
                            this@ReceiptCameraActivity,
                            "Foto gagal disimpan. Coba jepret lagi.",
                            Toast.LENGTH_SHORT,
                        ).show()
                    }
                }
            } finally {
                image.close()
            }
        }, cameraHandler)
        imageReader = reader

        try {
            val builder = device.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW).apply {
                addTarget(previewSurface)
                applyStandardControls(this)
            }
            previewRequestBuilder = builder

            @Suppress("DEPRECATION")
            device.createCaptureSession(
                listOf(previewSurface, reader.surface),
                object : CameraCaptureSession.StateCallback() {
                    override fun onConfigured(session: CameraCaptureSession) {
                        if (cameraDevice == null) return
                        captureSession = session
                        try {
                            session.setRepeatingRequest(builder.build(), null, cameraHandler)
                        } catch (e: CameraAccessException) {
                            Log.w(TAG, "setRepeatingRequest failed: ${e.javaClass.simpleName}")
                        }
                    }

                    override fun onConfigureFailed(session: CameraCaptureSession) {
                        Log.w(TAG, "CameraCaptureSession configuration failed")
                    }
                },
                cameraHandler,
            )
        } catch (e: Exception) {
            Log.w(TAG, "createPreviewSession failed: ${e.javaClass.simpleName}")
        }
    }

    private fun applyStandardControls(builder: CaptureRequest.Builder) {
        builder.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO)
        val afMode = when {
            supportedAfModes.contains(CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE) ->
                CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE
            supportedAfModes.contains(CaptureRequest.CONTROL_AF_MODE_AUTO) ->
                CaptureRequest.CONTROL_AF_MODE_AUTO
            else -> CaptureRequest.CONTROL_AF_MODE_OFF
        }
        builder.set(CaptureRequest.CONTROL_AF_MODE, afMode)
        builder.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
        builder.set(
            CaptureRequest.FLASH_MODE,
            if (torchEnabled && hasFlashUnit) {
                CaptureRequest.FLASH_MODE_TORCH
            } else {
                CaptureRequest.FLASH_MODE_OFF
            },
        )
    }

    private fun toggleTorch() {
        if (!hasFlashUnit) return
        torchEnabled = !torchEnabled
        flashButton.setKind(
            if (torchEnabled) ScannerIconButton.Kind.FLASH_ON else ScannerIconButton.Kind.FLASH_OFF,
        )
        flashButton.contentDescription = if (torchEnabled) "Matikan senter" else "Nyalakan senter"

        val session = captureSession ?: return
        val builder = previewRequestBuilder ?: return
        try {
            builder.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
            builder.set(
                CaptureRequest.FLASH_MODE,
                if (torchEnabled) CaptureRequest.FLASH_MODE_TORCH else CaptureRequest.FLASH_MODE_OFF,
            )
            session.setRepeatingRequest(builder.build(), null, cameraHandler)
        } catch (e: Exception) {
            Log.w(TAG, "toggleTorch failed: ${e.javaClass.simpleName}")
        }
    }

    private fun triggerTapToFocus(touchX: Float, touchY: Float) {
        val session = captureSession ?: return
        val builder = previewRequestBuilder ?: return
        val activeRect = sensorActiveRect ?: return
        if (maxAfRegions <= 0 || textureView.width <= 0 || textureView.height <= 0) return

        try {
            // Map portrait screen coordinates into back-camera sensor coordinates.
            val normX = (touchX / textureView.width).coerceIn(0f, 1f)
            val normY = (touchY / textureView.height).coerceIn(0f, 1f)
            val sensorX: Int
            val sensorY: Int
            when (sensorOrientation) {
                90 -> {
                    sensorX = (normY * activeRect.width()).roundToInt()
                    sensorY = ((1f - normX) * activeRect.height()).roundToInt()
                }
                270 -> {
                    sensorX = ((1f - normY) * activeRect.width()).roundToInt()
                    sensorY = (normX * activeRect.height()).roundToInt()
                }
                else -> {
                    sensorX = (normX * activeRect.width()).roundToInt()
                    sensorY = (normY * activeRect.height()).roundToInt()
                }
            }
            val halfW = activeRect.width() / 12
            val halfH = activeRect.height() / 12
            val focusRect = Rect(
                (sensorX - halfW).coerceIn(0, activeRect.width()),
                (sensorY - halfH).coerceIn(0, activeRect.height()),
                (sensorX + halfW).coerceIn(0, activeRect.width()),
                (sensorY + halfH).coerceIn(0, activeRect.height()),
            )
            val region = MeteringRectangle(focusRect, MeteringRectangle.METERING_WEIGHT_MAX - 1)
            builder.set(CaptureRequest.CONTROL_AF_REGIONS, arrayOf(region))
            builder.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_START)
            session.capture(builder.build(), null, cameraHandler)
            builder.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_IDLE)
            session.setRepeatingRequest(builder.build(), null, cameraHandler)
        } catch (e: Exception) {
            Log.w(TAG, "tapToFocus failed: ${e.javaClass.simpleName}")
        }
    }

    private fun captureStillPhoto() {
        if (isCapturing) return
        val device = cameraDevice ?: return
        val session = captureSession ?: return
        val reader = imageReader ?: return

        isCapturing = true
        shutterSpinner.visibility = View.VISIBLE

        try {
            val captureBuilder = device.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE).apply {
                addTarget(reader.surface)
                applyStandardControls(this)
                set(CaptureRequest.JPEG_ORIENTATION, computeJpegOrientation())
                set(CaptureRequest.JPEG_QUALITY, 92.toByte())
            }
            session.capture(
                captureBuilder.build(),
                object : CameraCaptureSession.CaptureCallback() {
                    override fun onCaptureCompleted(
                        session: CameraCaptureSession,
                        request: CaptureRequest,
                        result: TotalCaptureResult,
                    ) = Unit
                },
                cameraHandler,
            )
        } catch (e: Exception) {
            Log.w(TAG, "captureStillPhoto failed: ${e.javaClass.simpleName}")
            isCapturing = false
            shutterSpinner.visibility = View.GONE
            Toast.makeText(this, "Gagal mengambil foto. Coba lagi.", Toast.LENGTH_SHORT).show()
        }
    }

    private fun computeJpegOrientation(): Int {
        @Suppress("DEPRECATION")
        val rotation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.rotation ?: Surface.ROTATION_0
        } else {
            windowManager.defaultDisplay.rotation
        }
        val deviceDegrees = when (rotation) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        return (sensorOrientation + deviceDegrees) % 360
    }

    private fun configureTransform(viewWidth: Int, viewHeight: Int) {
        if (viewWidth <= 0 || viewHeight <= 0) return
        val swapped = sensorOrientation == 90 || sensorOrientation == 270
        val bufferW = if (swapped) previewSize.height.toFloat() else previewSize.width.toFloat()
        val bufferH = if (swapped) previewSize.width.toFloat() else previewSize.height.toFloat()
        val viewRatio = viewWidth.toFloat() / viewHeight.toFloat()
        val bufferRatio = bufferW / bufferH

        val scaleX: Float
        val scaleY: Float
        if (bufferRatio > viewRatio) {
            scaleX = bufferRatio / viewRatio
            scaleY = 1f
        } else {
            scaleX = 1f
            scaleY = viewRatio / bufferRatio
        }
        val matrix = Matrix()
        matrix.setScale(scaleX, scaleY, viewWidth / 2f, viewHeight / 2f)
        runOnUiThread {
            textureView.setTransform(matrix)
        }
    }

    private fun launchGalleryPicker() {
        if (isCapturing) return
        pickingGallery = true
        val pickIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Intent(MediaStore.ACTION_PICK_IMAGES).apply { type = "image/*" }
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(pickIntent, REQ_GALLERY_PICK)
        } catch (e: Exception) {
            pickingGallery = false
            Toast.makeText(this, "Tidak dapat membuka galeri.", Toast.LENGTH_SHORT).show()
        }
    }

    private fun writeTempCaptureBytes(bytes: ByteArray): File? = try {
        val dir = File(cacheDir, "receipt_scan").apply { mkdirs() }
        val file = File(dir, "capture_${System.currentTimeMillis()}.jpg")
        FileOutputStream(file).use { it.write(bytes) }
        file
    } catch (e: Exception) {
        Log.w(TAG, "writeTempCaptureBytes failed: ${e.javaClass.simpleName}")
        null
    }

    private fun copyUriToTempFile(uri: Uri): File? = try {
        val dir = File(cacheDir, "receipt_scan").apply { mkdirs() }
        val file = File(dir, "gallery_${System.currentTimeMillis()}.img")
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(file).use { output ->
                input.copyTo(output)
            }
        } ?: return null
        if (file.length() > 0L) file else {
            file.delete()
            null
        }
    } catch (e: Exception) {
        Log.w(TAG, "copyUriToTempFile failed: ${e.javaClass.simpleName}")
        null
    }

    private fun finishWithFile(source: String, file: File) {
        val data = Intent().apply {
            putExtra(EXTRA_SOURCE, source)
            putExtra(EXTRA_FILE_PATH, file.absolutePath)
        }
        setResult(RESULT_OK, data)
        finish()
    }

    private fun startCameraThread() {
        if (cameraThread != null) return
        val thread = HandlerThread("CashFlowCamera2").apply { start() }
        cameraThread = thread
        cameraHandler = Handler(thread.looper)
    }

    private fun stopCameraThread() {
        val thread = cameraThread ?: return
        thread.quitSafely()
        try {
            thread.join(1000)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        cameraThread = null
        cameraHandler = null
    }

    private fun closeCamera() {
        try {
            if (torchEnabled) {
                val session = captureSession
                val builder = previewRequestBuilder
                if (session != null && builder != null) {
                    builder.set(CaptureRequest.FLASH_MODE, CaptureRequest.FLASH_MODE_OFF)
                    session.setRepeatingRequest(builder.build(), null, cameraHandler)
                }
            }
        } catch (_: Exception) {
        }
        try {
            captureSession?.close()
        } catch (_: Exception) {
        }
        captureSession = null
        try {
            cameraDevice?.close()
        } catch (_: Exception) {
        }
        cameraDevice = null
        try {
            imageReader?.close()
        } catch (_: Exception) {
        }
        imageReader = null
        previewRequestBuilder = null
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics,
        ).roundToInt()

    /**
     * Draws a translucent dark scrim with a rounded vertical receipt cutout,
     * crisp Mint Green corner brackets, a guidance caption, and a transient
     * tap-to-focus ring.
     */
    private class ReceiptViewfinderOverlay(context: Context) : View(context) {
        private val density = context.resources.displayMetrics.density
        private val scrimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#8C0C0E18")
        }
        private val clearPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        }
        private val frameBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#4DFFFFFF")
            style = Paint.Style.STROKE
            strokeWidth = 1.2f * density
        }
        private val cornerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = BRAND_MINT
            style = Paint.Style.STROKE
            strokeWidth = 3.5f * density
            strokeCap = Paint.Cap.ROUND
        }
        private val pillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#990F1220")
        }
        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 13f * density
            textAlign = Paint.Align.CENTER
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
        }
        private val focusPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = BRAND_MINT
            style = Paint.Style.STROKE
            strokeWidth = 2f * density
        }

        private var focusX = -1f
        private var focusY = -1f
        private val hideFocusRunnable = Runnable {
            focusX = -1f
            focusY = -1f
            invalidate()
        }

        init {
            setLayerType(LAYER_TYPE_SOFTWARE, null)
        }

        fun showFocusIndicator(x: Float, y: Float) {
            removeCallbacks(hideFocusRunnable)
            focusX = x
            focusY = y
            invalidate()
            postDelayed(hideFocusRunnable, 900L)
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return

            val rectW = w * 0.84f
            val rectH = min(h * 0.56f, rectW * 1.48f)
            val left = (w - rectW) / 2f
            val top = (h - rectH) / 2f - (14f * density)
            val frame = RectF(left, top, left + rectW, top + rectH)
            val cornerR = 18f * density

            // Dark scrim with transparent receipt window
            canvas.drawRect(0f, 0f, w, h, scrimPaint)
            canvas.drawRoundRect(frame, cornerR, cornerR, clearPaint)
            canvas.drawRoundRect(frame, cornerR, cornerR, frameBorderPaint)

            // Crisp Mint Green L-brackets at all four corners
            val arm = 26f * density
            val p = Path()
            // Top-left
            p.moveTo(frame.left, frame.top + arm)
            p.lineTo(frame.left, frame.top + cornerR)
            p.quadTo(frame.left, frame.top, frame.left + cornerR, frame.top)
            p.lineTo(frame.left + arm, frame.top)
            // Top-right
            p.moveTo(frame.right - arm, frame.top)
            p.lineTo(frame.right - cornerR, frame.top)
            p.quadTo(frame.right, frame.top, frame.right, frame.top + cornerR)
            p.lineTo(frame.right, frame.top + arm)
            // Bottom-left
            p.moveTo(frame.left, frame.bottom - arm)
            p.lineTo(frame.left, frame.bottom - cornerR)
            p.quadTo(frame.left, frame.bottom, frame.left + cornerR, frame.bottom)
            p.lineTo(frame.left + arm, frame.bottom)
            // Bottom-right
            p.moveTo(frame.right - arm, frame.bottom)
            p.lineTo(frame.right - cornerR, frame.bottom)
            p.quadTo(frame.right, frame.bottom, frame.right, frame.bottom - cornerR)
            p.lineTo(frame.right, frame.bottom - arm)
            canvas.drawPath(p, cornerPaint)

            // Hint pill below frame
            val hint = "Arahkan ke struk atau bukti bayar"
            val textW = textPaint.measureText(hint)
            val pillW = textW + 28f * density
            val pillH = 32f * density
            val pillTop = frame.bottom + 14f * density
            val pillRect = RectF(
                (w - pillW) / 2f,
                pillTop,
                (w + pillW) / 2f,
                pillTop + pillH,
            )
            canvas.drawRoundRect(pillRect, pillH / 2f, pillH / 2f, pillPaint)
            val textY = pillRect.centerY() - (textPaint.descent() + textPaint.ascent()) / 2f
            canvas.drawText(hint, w / 2f, textY, textPaint)

            // Transient tap-to-focus ring
            if (focusX >= 0f && focusY >= 0f) {
                canvas.drawCircle(focusX, focusY, 26f * density, focusPaint)
            }
        }
    }

    /** Crisp anti-aliased circular icon button (no Material/AppCompat resource dependencies). */
    private class ScannerIconButton(
        context: Context,
        private var kind: Kind,
    ) : View(context) {
        enum class Kind { CLOSE, FLASH_OFF, FLASH_ON, GALLERY }

        private val density = context.resources.displayMetrics.density
        private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val iconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val fillIconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
        }

        init {
            isClickable = true
            isFocusable = true
        }

        fun setKind(newKind: Kind) {
            kind = newKind
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val cx = width / 2f
            val cy = height / 2f
            val r = min(width, height) / 2f - density

            val isFlashOn = kind == Kind.FLASH_ON
            bgPaint.color = if (isFlashOn) BRAND_MINT else Color.parseColor("#80121420")
            canvas.drawCircle(cx, cy, r, bgPaint)

            val fg = if (isFlashOn) Color.parseColor("#121420") else Color.WHITE
            iconPaint.color = fg
            iconPaint.strokeWidth = 2.1f * density
            fillIconPaint.color = fg

            when (kind) {
                Kind.CLOSE -> {
                    val d = 7f * density
                    canvas.drawLine(cx - d, cy - d, cx + d, cy + d, iconPaint)
                    canvas.drawLine(cx + d, cy - d, cx - d, cy + d, iconPaint)
                }
                Kind.FLASH_ON, Kind.FLASH_OFF -> {
                    val bolt = Path().apply {
                        moveTo(cx + 1.5f * density, cy - 9.5f * density)
                        lineTo(cx - 6.5f * density, cy + 1f * density)
                        lineTo(cx - 0.5f * density, cy + 1f * density)
                        lineTo(cx - 2f * density, cy + 9.5f * density)
                        lineTo(cx + 6.5f * density, cy - 1.5f * density)
                        lineTo(cx + 0.5f * density, cy - 1.5f * density)
                        close()
                    }
                    if (isFlashOn) {
                        canvas.drawPath(bolt, fillIconPaint)
                    } else {
                        canvas.drawPath(bolt, iconPaint)
                        canvas.drawLine(
                            cx - 8.5f * density,
                            cy - 8.5f * density,
                            cx + 8.5f * density,
                            cy + 8.5f * density,
                            iconPaint,
                        )
                    }
                }
                Kind.GALLERY -> {
                    val half = 9f * density
                    val box = RectF(cx - half, cy - half, cx + half, cy + half)
                    canvas.drawRoundRect(box, 3f * density, 3f * density, iconPaint)
                    // Sun dot
                    canvas.drawCircle(cx - 3.5f * density, cy - 3.5f * density, 1.8f * density, fillIconPaint)
                    // Mountain polyline
                    val mtn = Path().apply {
                        moveTo(cx - 7.5f * density, cy + 6.5f * density)
                        lineTo(cx - 2f * density, cy + 1f * density)
                        lineTo(cx + 1.5f * density, cy + 4.5f * density)
                        lineTo(cx + 4.5f * density, cy + 1.5f * density)
                        lineTo(cx + 7.5f * density, cy + 6.5f * density)
                    }
                    canvas.drawPath(mtn, iconPaint)
                }
            }
        }
    }

    /** E-wallet shutter button: outer translucent ring + crisp white inner disc. */
    private class ShutterButtonView(context: Context) : View(context) {
        private val density = context.resources.displayMetrics.density
        private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = 3.5f * density
        }
        private val innerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.FILL
        }

        init {
            isClickable = true
            isFocusable = true
        }

        override fun onTouchEvent(event: MotionEvent): Boolean {
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    scaleX = 0.93f
                    scaleY = 0.93f
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    scaleX = 1f
                    scaleY = 1f
                }
            }
            return super.onTouchEvent(event)
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val cx = width / 2f
            val cy = height / 2f
            val outerR = min(width, height) / 2f - 3f * density
            canvas.drawCircle(cx, cy, outerR, ringPaint)
            canvas.drawCircle(cx, cy, outerR - 6.5f * density, innerPaint)
        }
    }
}
