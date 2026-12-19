package com.yf.lelian.hxi

import android.app.PictureInPictureParams
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Rect
import android.net.wifi.WifiManager
import android.os.Build
import android.util.Rational
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "idsfun/media"
    private val volumeChannelName = "idsfun/volume_key"
    private var mediaChannel: MethodChannel? = null
    private var volumeChannel: MethodChannel? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    @Volatile private var volumeKeyPagingEnabled: Boolean = false
    private var interceptedVolumeDownKeyCode: Int? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        mediaChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        mediaChannel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportsPip" -> result.success(
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
                    )
                    "enterPip" -> enterPip(call.arguments as? Map<*, *>, result)
                    "acquireMulticastLock" -> {
                        try {
                            val wifiManager = applicationContext
                                .getSystemService(Context.WIFI_SERVICE) as WifiManager
                            multicastLock?.let { if (it.isHeld) it.release() }
                            multicastLock = wifiManager
                                .createMulticastLock("idsfun_dlna")
                                .apply {
                                    setReferenceCounted(false)
                                    acquire()
                                }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "releaseMulticastLock" -> {
                        releaseMulticastLock()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        volumeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, volumeChannelName)
        volumeChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setVolumeKeyPagingEnabled" -> {
                    volumeKeyPagingEnabled = (call.arguments as? Boolean) == true
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val isVolumeKey = event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
            event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
        if (!isVolumeKey) return super.dispatchKeyEvent(event)

        // 已拦截的 DOWN，对应 UP 也必须吞掉（即使此时开关已关闭），避免系统弹音量条
        if (event.action == KeyEvent.ACTION_UP &&
            interceptedVolumeDownKeyCode == event.keyCode
        ) {
            interceptedVolumeDownKeyCode = null
            return true
        }

        if (volumeKeyPagingEnabled) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                if (event.repeatCount == 0) {
                    interceptedVolumeDownKeyCode = event.keyCode
                    val method =
                        if (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) "onVolumeDown" else "onVolumeUp"
                    try {
                        volumeChannel?.invokeMethod(method, null)
                    } catch (_: Exception) {
                    }
                }
                return true
            }
            if (event.action == KeyEvent.ACTION_UP) {
                interceptedVolumeDownKeyCode = null
                return true
            }
            // MULTIPLE 等其他动作也吞掉
            return true
        }

        return super.dispatchKeyEvent(event)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (interceptedVolumeDownKeyCode == keyCode ||
            (volumeKeyPagingEnabled &&
                (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN))
        ) {
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean {
        if (interceptedVolumeDownKeyCode == keyCode ||
            (volumeKeyPagingEnabled &&
                (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN))
        ) {
            return true
        }
        return super.onKeyUp(keyCode, event)
    }

    private fun enterPip(args: Map<*, *>?, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            !packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
        ) {
            result.success(false)
            return
        }
        val rawAspect = (args?.get("aspectRatio") as? Number)?.toDouble()
            ?: (16.0 / 9.0)
        val aspect = rawAspect.coerceIn(0.418410, 2.39)
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational((aspect * 100000).toInt(), 100000))
        val rect = (args?.get("sourceRect") as? List<*>)
            ?.mapNotNull { (it as? Number)?.toInt() }
        if (rect != null && rect.size == 4) {
            val left = rect[0]
            val top = rect[1]
            val right = left + rect[2]
            val bottom = top + rect[3]
            if (right > left && bottom > top) {
                builder.setSourceRectHint(Rect(left, top, right, bottom))
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(false)
            builder.setSeamlessResizeEnabled(true)
        }
        result.success(enterPictureInPictureMode(builder.build()))
    }

    private fun releaseMulticastLock() {
        try {
            multicastLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
        }
        multicastLock = null
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration?
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        mediaChannel?.invokeMethod("pipStateChanged", mapOf("inPip" to isInPictureInPictureMode))
    }

    override fun onDestroy() {
        releaseMulticastLock()
        super.onDestroy()
    }
}
