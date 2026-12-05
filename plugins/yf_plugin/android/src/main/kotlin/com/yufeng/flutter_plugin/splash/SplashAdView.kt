package com.yufeng.flutter_plugin.splash

import android.app.Activity
import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import com.yufeng.ads.YFAdBuilder
import com.yufeng.ads.splash.YFSplashAd
import com.yufeng.flutter_plugin.FlutterAdConfig
import com.yufeng.flutter_plugin.FlutterAdEventPlugin
import com.yufeng.flutter_plugin.NO_ACTIVITY_MESSAGE
import com.yufeng.flutter_plugin.ViewChannels
import com.yufeng.flutter_plugin.reward.RewardAd
import com.yufeng.listener.AdError
import com.yufeng.listener.YFSplashAdListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlin.properties.Delegates

class SplashAdView(
    activity: Activity?,
    context: Context?,
    messenger: BinaryMessenger?,
    id: Int,
    param: Map<String?, Any?>
) : PlatformView, YFSplashAdListener {
    private val TAG = "SplashAdView"
    private var mContainer: FrameLayout? = null

    private var splashAd: YFSplashAd? = null

    private var channel: MethodChannel?

    private var adId by Delegates.notNull<String>()


    init {
        // 取不到 Activity 时（宿主已经离开）用工厂给的 context 建容器，不创建广告
        mContainer = FrameLayout(activity ?: requireNotNull(context))
        mContainer?.layoutParams?.width = ViewGroup.LayoutParams.WRAP_CONTENT
        mContainer?.layoutParams?.height = ViewGroup.LayoutParams.WRAP_CONTENT

        val adIdStr = param["adId"] as String
        adId = adIdStr
        channel = messenger?.let { MethodChannel(it, ViewChannels.nameFor(FlutterAdConfig.splashAdView, param)) }
        if (activity != null) {
            loadAd(activity)
        } else {
            onError(AdError(0, NO_ACTIVITY_MESSAGE))
        }
    }

    private fun loadAd(activity: Activity) {

        val builder = YFAdBuilder.Builder().setAdId(adId).build()

        splashAd = mContainer?.let { YFSplashAd(builder, activity, it, this) }
    }

    override fun getView(): View {
        return mContainer!!
    }

    override fun dispose() {
        // 开屏在库里没有 destroy()：只放掉引用、不再向 Dart 发事件
        splashAd = null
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
        GlobalScope.launch(start = CoroutineStart.UNDISPATCHED) {
            coroutineScope {
                if (p0 != null) {
                    val map: MutableMap<String, Any?> = mutableMapOf(
                        "adType" to TAG,
                        "onAdMethod" to "onError",
                        "code" to p0.code,
                        "message" to p0.msg

                        /*"code" to 0,
                        "message" to p0.toString()*/
                    )
                    channel?.invokeMethod("onError", map)
                } else {

                    val map: MutableMap<String, Any?> = mutableMapOf(
                        "adType" to TAG,
                        "onAdMethod" to "onError",
                        "code" to 0,
                        "message" to "未知原因"
                    )
                    channel?.invokeMethod("onError", map)

                }
            }
        }
    }

    override fun onClose() {
        channel?.invokeMethod("onClose", "")
    }

    override fun onClick() {
        channel?.invokeMethod("onClick", "")
    }


}