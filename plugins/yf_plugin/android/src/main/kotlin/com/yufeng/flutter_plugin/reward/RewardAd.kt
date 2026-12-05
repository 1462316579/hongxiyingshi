package com.yufeng.flutter_plugin.reward

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.util.Log
import com.yufeng.ads.YFAdBuilder
import com.yufeng.ads.YFAdBuilder.Builder
import com.yufeng.ads.reward.YFRewardAd
import com.yufeng.flutter_plugin.AdEvent
import com.yufeng.flutter_plugin.FlutterAdEventPlugin
import com.yufeng.listener.AdError
import com.yufeng.listener.YFRewardAdListener
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlin.properties.Delegates


@SuppressLint("StaticFieldLeak")
object RewardAd {
    private val TAG = "RewardVideoAd"

    private lateinit var context: Context
    private var adId by Delegates.notNull<String>()
    private var rewardAd: YFRewardAd? = null
    private lateinit var extra: Map<String, String>
    private lateinit var userId: String
    private lateinit var builder: YFAdBuilder

    fun init(context: Context, adId: String) {
        this.context = context
        this.adId = adId
        loadRewardAd()
    }

    fun init(context: Context, adId: String, extra: Map<String, String>, userId: String) {
        this.context = context
        this.adId = adId
        this.extra = extra
        this.userId = userId
        loadRewardAd(extra, userId)
    }

    private fun loadRewardAd() {
        builder = Builder().setAdId(adId).build()
        rewardAd = YFRewardAd(builder, context as Activity?, yfRewardListener)
    }

    private fun loadRewardAd(extra: Map<String, String>, userId: String) {
        builder =
            Builder().setAdId(adId).setUserId(userId).setRewardExtraData(extra).build()

        rewardAd = YFRewardAd(builder, context as Activity?, yfRewardListener)
    }




    private var yfRewardListener = object : YFRewardAdListener {
        override fun onLoaded() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onLoaded").toMap())
        }

        override fun onExposure() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onExposure").toMap())
        }

        override fun onError(p0: AdError?) {

            Log.e(TAG, "onError: ")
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

        override fun onReward(p0: MutableMap<String, Any>?) {
            Log.e(TAG, "onReward: " )
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onReward").toMap())
        }

        override fun onVideoComplete() {
            FlutterAdEventPlugin.sendContent(AdEvent(TAG, "onVideoComplete").toMap())
        }

    }
}