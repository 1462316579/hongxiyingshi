package com.yufeng.flutter_plugin.splash

import android.content.Context
import com.yufeng.flutter_plugin.ActivityHolder
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

internal class SplashAdViewFactory(
    private val messenger: BinaryMessenger,
    private val activityHolder: ActivityHolder
) : PlatformViewFactory(
    StandardMessageCodec.INSTANCE
) {

    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
        val params = args as Map<String?, Any?>
        return SplashAdView(activityHolder.current, context, messenger, viewId, params)
    }

}
