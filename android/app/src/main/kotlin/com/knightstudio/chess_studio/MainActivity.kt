package com.knightstudio.chess_studio

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "knight/engine")
            .setMethodCallHandler { call, result ->
                if (call.method == "path") {
                    result.success(applicationInfo.nativeLibraryDir + "/libstockfish.so")
                } else result.notImplemented()
            }
    }
}
