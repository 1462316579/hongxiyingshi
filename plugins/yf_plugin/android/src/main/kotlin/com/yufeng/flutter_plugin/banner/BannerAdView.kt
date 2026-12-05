package com.yufeng.flutter_plugin.banner

import android.app.Activity
import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import com.yufeng.ads.YFAdBuilder
import com.yufeng.ads.YFAdBuilder.Builder
import com.yufeng.ads.banner.YFBannerAd
import com.yufeng.flutter_plugin.FlutterAdConfig
import com.yufeng.flutter_plugin.NO_ACTIVITY_MESSAGE
import com.yufeng.flutter_plugin.ViewChannels
import com.yufeng.listener.AdError
import com.yufeng.listener.YFBannerAdListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import kotlin.properties.Delegates

internal class BannerAdView(
    activity: Activity?,
    context: Context?,
    messenger: BinaryMessenger?,
    param: Map<String?, Any?>
) : PlatformView, YFBannerAdListener {

    private val TAG = "BannerAdView"

    private var mContainer: FrameLayout? = null

    private var viewWidth: Float
    private var viewHeight: Float

    private var yfBannerAd: YFBannerAd? = null

    private var channel: MethodChannel?


    private var adId by Delegates.notNull<String>()


    init {
        // codeId = param["androidId"] as String
        var width = param["viewWidth"] as Double
        var height = param["viewHeight"] as Double
        val adIdStr = param["adId"] as String
        adId = adIdStr
        viewWidth = width.toFloat()
        viewHeight = height.toFloat()
        // 取不到 Activity 时（宿主已经离开）用工厂给的 context 建容器，不创建广告
        mContainer = FrameLayout(activity ?: requireNotNull(context))
        mContainer?.layoutParams?.width = ViewGroup.LayoutParams.WRAP_CONTENT
        mContainer?.layoutParams?.height = ViewGroup.LayoutParams.WRAP_CONTENT

        channel = messenger?.let { MethodChannel(it, ViewChannels.nameFor(FlutterAdConfig.bannerAdView, param)) }
        if (activity != null) {
            loadBannerAd(activity)
        } else {
            onError(AdError(0, NO_ACTIVITY_MESSAGE))
        }
    }

    private fun loadBannerAd(activity: Activity) {
        val builder = Builder().setAdId(adId).build()
        yfBannerAd = YFBannerAd(builder, activity, mContainer, this)
    }


    override fun getView(): View? {
        return mContainer!!
    }

    override fun dispose() {
        // 通知库：排队中的请求丢弃，进行中的停下，之后不再回调
        yfBannerAd?.destroy()
        yfBannerAd = null
        // 视图销毁之后不再向 Dart 发事件
        channel = null
        mContainer?.removeAllViews()
    }

    override fun onLoaded() {
        channel?.invokeMethod("onLoaded", "")
    }

    override fun onExposure() {
        channel?.invokeMethod("onExposure", "")
    }

    override fun onError(p0: AdError?) {
        if (p0 != null) {
            val map: MutableMap<String, Any> =
                mutableMapOf("code" to p0.code, "message" to p0.msg)
            channel?.invokeMethod("onError", map)
        }
    }

    override fun onClose() {
        channel?.invokeMethod("onClose", "")
    }

    override fun onClick() {
        channel?.invokeMethod("onClick", "")
    }


}