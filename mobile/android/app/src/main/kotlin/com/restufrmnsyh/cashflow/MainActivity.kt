package com.restufrmnsyh.cashflow

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var receiptOcrCoordinator: ReceiptOcrCoordinator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ReceiptOcrCoordinator.CHANNEL_NAME,
        )
        val coordinator = ReceiptOcrCoordinator(this, channel)
        channel.setMethodCallHandler { call, result ->
            coordinator.onMethodCall(call, result)
        }
        receiptOcrCoordinator = coordinator
        coordinator.handleIncomingIntent(intent, isWarmIntent = false)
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
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        receiptOcrCoordinator?.dispose()
        receiptOcrCoordinator = null
        super.onDestroy()
    }
}
