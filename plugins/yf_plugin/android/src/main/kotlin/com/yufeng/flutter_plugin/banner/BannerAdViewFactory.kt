package com.yufeng.flutter_plugin.banner

import android.content.Context
import com.yufeng.flutter_plugin.ActivityHolder
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

internal class BannerAdViewFactory(
    private val messenger: BinaryMessenger,
    private val activityHolder: ActivityHolder
):PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
        val params = args as Map<String?, Any?>
        return BannerAdView(activityHolder.current, context, messenger, params)
    }

}
