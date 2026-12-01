package com.iivan.app

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val memoryChannel = "com.iivan.app/memory"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, memoryChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "getMemoryInfo") {
                    val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val memInfo = ActivityManager.MemoryInfo()
                    activityManager.getMemoryInfo(memInfo)

                    result.success(
                        mapOf(
                            "totalRamBytes" to memInfo.totalMem,
                            "availableRamBytes" to memInfo.availMem,
                            "lowMemory" to memInfo.lowMemory,
                            "thresholdBytes" to memInfo.threshold
                        )
                    )
                } else {
                    result.notImplemented()
                }
            }
    }
}
