package com.yufeng.flutter_plugin.unifiedInterstitial

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.util.Log
import com.yufeng.ads.YFAdBuilder
import com.yufeng.ads.interstitial.YFInterstitialAd
import com.yufeng.flutter_plugin.AdEvent
import com.yufeng.flutter_plugin.FlutterAdEventPlugin
import com.yufeng.flutter_plugin.reward.RewardAd
import com.yufeng.listener.AdError
import com.yufeng.listener.YFInterstitialAdListener
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking

import kotlin.properties.Delegates


@SuppressLint("StaticFieldLeak")
object UnifiedInterstitialAd {

    private val TAG = "UnifiedInterstitialAd"
    private lateinit var context: Context
    private var adId by Delegates.notNull<String>()
    private var halfUnifiedInterstitial: YFInterstitialAd? = null
    private lateinit var builder: YFAdBuilder

    fun init(context: Context, adId: String) {
        this.context = context
        this.adId = adId
        loadAd()
    }

    private fun loadAd() {
        builder = YFAdBuilder.Builder().setAdId(adId).build()

        halfUnifiedInterstitial =
            YFInterstitialAd(builder, context as Activity, yfInterstitialAdListener)
    }

    private var yfInterstitialAdListener = object : YFInterstitialAdListener {
        override fun onLoaded() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onLoaded").toMap())
        }

        override fun onExposure() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onExposure").toMap())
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

                            /*   "code" to 0,
                               "message" to p0.toString()*/
                        )
                        FlutterAdEventPlugin.sendContent(map)
                    } else {
                        FlutterAdEventPlugin.sendContent(
                            mutableMapOf(
                                "adType" to TAG,
                                "onAdMethod" to "onError",
                                "code" to 0,
                                "message" to "未知原因"
                            )
                        )
                    }
                }
            }
        }

        override fun onClose() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onClose").toMap())
        }

        override fun onClick() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onClick").toMap())
        }
    }

}