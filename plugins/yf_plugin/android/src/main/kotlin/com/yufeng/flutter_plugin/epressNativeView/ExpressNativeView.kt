package com.yufeng.flutter_plugin.epressNativeView

import android.app.Activity
import android.content.Context
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import com.yufeng.ads.YFAdBuilder.Builder
import com.yufeng.ads.nativeExpress.YFNativeExpressAd
import com.yufeng.flutter_plugin.FlutterAdConfig
import com.yufeng.flutter_plugin.FlutterAdEventPlugin
import com.yufeng.flutter_plugin.NO_ACTIVITY_MESSAGE
import com.yufeng.flutter_plugin.ViewChannels
import com.yufeng.flutter_plugin.reward.RewardAd
import com.yufeng.listener.AdError
import com.yufeng.listener.YFNativeAdListener
import com.yufeng.listener.YFNativeUnifiedADListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.DelicateCoroutinesApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlin.properties.Delegates

class ExpressNativeView(
    activity: Activity?,
    context: Context?,
    messenger: BinaryMessenger?,
    param: Map<String?, Any?>
) : PlatformView, YFNativeAdListener {

    private val TAG = "ExpressNativeView"
    private var mContainer: FrameLayout? = null

    private var nativeAd: YFNativeExpressAd? = null

    private var channel: MethodChannel?

    private var adId by Delegates.notNull<String>()


    init {
        // 取不到 Activity 时（宿主已经离开）用工厂给的 context 建容器，不创建广告
        mContainer = FrameLayout(activity ?: requireNotNull(context))
        mContainer?.layoutParams?.width = ViewGroup.LayoutParams.MATCH_PARENT
        mContainer?.layoutParams?.height = ViewGroup.LayoutParams.WRAP_CONTENT

        val adIdStr = param["adId"] as String
        Log.e(TAG, ": ExpressNativeView$param")
        adId = adIdStr
        channel = messenger?.let { MethodChannel(it, ViewChannels.nameFor(FlutterAdConfig.nativeAdView, param)) }
        if (activity != null) {
            loadAd(activity)
        } else {
            onError(AdError(0, NO_ACTIVITY_MESSAGE))
        }
    }

    private fun loadAd(activity: Activity) {
        val build = Builder().setAdId(adId).build()
        nativeAd = YFNativeExpressAd(build, activity, mContainer, this)
    }


    override fun getView(): View? {
        return mContainer!!
    }

    override fun dispose() {
        // 通知库：排队中的请求丢弃，进行中的停下，之后不再回调
        nativeAd?.destroy()
        nativeAd = null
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

    @OptIn(DelicateCoroutinesApi::class)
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

