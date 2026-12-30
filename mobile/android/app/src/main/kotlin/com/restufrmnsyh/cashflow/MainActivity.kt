package com.restufrmnsyh.cashflow

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var receiptOcrCoordinator: ReceiptOcrCoordinator? = null
    private var exportFileCoordinator: ExportFileCoordinator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ocrChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ReceiptOcrCoordinator.CHANNEL_NAME,
        )
        val ocrCoordinator = ReceiptOcrCoordinator(this, ocrChannel)
        ocrChannel.setMethodCallHandler { call, result ->
            ocrCoordinator.onMethodCall(call, result)
        }
        receiptOcrCoordinator = ocrCoordinator
        ocrCoordinator.handleIncomingIntent(intent, isWarmIntent = false)

        val exportChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ExportFileCoordinator.CHANNEL_NAME,
        )
        val fileExportCoordinator = ExportFileCoordinator(this)
        exportChannel.setMethodCallHandler { call, result ->
            fileExportCoordinator.onMethodCall(call, result)
        }
        exportFileCoordinator = fileExportCoordinator
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiptOcrCoordinator?.handleIncomingIntent(intent, isWarmIntent = true)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (receiptOcrCoordinator?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (exportFileCoordinator?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        receiptOcrCoordinator?.dispose()
        receiptOcrCoordinator = null
        exportFileCoordinator?.dispose()
        exportFileCoordinator = null
        super.onDestroy()
    }
}
