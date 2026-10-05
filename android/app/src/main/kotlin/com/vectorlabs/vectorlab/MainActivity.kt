package com.vectorlabs.vectorlab

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode

class MainActivity : FlutterActivity() {
    // TextureView avoids SurfaceView blanking on some Mali GPUs (SM-M135F)
    // after large widget-tree swaps (demo / Telegram login → shell).
    override fun getRenderMode(): RenderMode = RenderMode.texture
}
