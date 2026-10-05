package com.vectorlabs.vectorlab

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // TextureView avoids SurfaceView blanking on some Mali GPUs (SM-M135F)
    // after large widget-tree swaps (demo / Telegram login → shell).
    override fun getRenderMode(): RenderMode = RenderMode.texture

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vectorlab/login")
            .setMethodCallHandler { call, result ->
                if (call.method != "openFreshTelegram") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val url = call.argument<String>("url")
                if (url.isNullOrBlank()) {
                    result.error("bad_url", "Missing login url", null)
                    return@setMethodCallHandler
                }
                startActivity(
                    Intent(this, FreshTelegramLoginActivity::class.java)
                        .putExtra(FreshTelegramLoginActivity.EXTRA_URL, url),
                )
                result.success(null)
            }
    }
}
