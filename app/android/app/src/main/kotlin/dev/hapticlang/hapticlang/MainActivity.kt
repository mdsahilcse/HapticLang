package dev.hapticlang.hapticlang

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var haptics: HapticChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        haptics = HapticChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    /**
     * Foreground-only feature: cancel all scheduled output when interrupted.
     * Dart also stops via AppLifecycleListener; this covers the native gap.
     */
    override fun onPause() {
        haptics?.cancel()
        super.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        haptics?.dispose()
        haptics = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
