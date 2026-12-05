package com.yufeng.flutter_plugin

import android.app.Activity
import android.content.Context
import android.util.Log
import com.yufeng.AdConfig
import com.yufeng.YFSdk
import com.yufeng.ads.YFAdBuilder
import com.yufeng.ads.reward.YFRewardAd
import com.yufeng.flutter_plugin.reward.RewardAd
import com.yufeng.flutter_plugin.unifiedInterstitial.UnifiedInterstitialAd
import com.yufeng.listener.AdError
import com.yufeng.listener.YFRewardAdListener
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

/** FlutterPlugin */
class ADFlutterPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {
    /// The MethodChannel that will the communication between Flutter and native Android
    ///
    /// This local reference serves to register the plugin with the Flutter Engine and unregister it
    /// when the Flutter Engine is detached from the Activity
    private lateinit var channel: MethodChannel
    private var applicationContext: Context? = null

    /** 插件持有的宿主 Activity；视图工厂每次创建视图时从这里取。 */
    internal val activityHolder = ActivityHolder()


    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "yf_plugin")
        channel.setMethodCallHandler(this)

        applicationContext = flutterPluginBinding.applicationContext
        FlutterAdEventPlugin().onAttachedToEngine(flutterPluginBinding)
        // 视图工厂在引擎挂上时注册一次，不带 Activity；它们每次创建视图时从 activityHolder 取当前的那个。
        FlutterAdViewPlugin.registerWith(flutterPluginBinding, activityHolder)
    }

    override fun onMethodCall(call: MethodCall, result: Result) {

        when (call.method) {
            "getPlatformVersion" -> {
                result.success("Android ${android.os.Build.VERSION.RELEASE}")
            }

            "init" -> {
                val appId = call.argument<String>("appId")

                // 库的回调可能来多次（失败后超时再失败，或超时之后又成功），这里只把第一次交给 Dart 侧。
                handleInit(appId, result, SdkInit { id, onDone ->
                    // 在闭包里解析可选参数：万一出错，handleInit 会接住并回复 false
                    val options = InitOptions.from(call.arguments)
                    val builder = AdConfig.Builder().appId(id)
                    options.timeoutMillis?.let { builder.setTimeout(it) }
                    // 传了才调（true、false 照传）；没传用库的默认值（1.2.2 起开启）
                    options.noFillBackoff?.let { builder.setNoFillBackoff(it) }
                    val config = builder.build()
                    YFSdk.initSdk(applicationContext, config, object : YFSdk.InitCallback {
                        override fun success() {
                            onDone(true)
                        }

                        override fun fail(p0: Int, p1: String?) {
                            onDone(false)
                        }
                    })
                })
            }

            "reward" -> {
                val adId = call.argument<String>("adId")
                val extra = call.argument<Map<String, String>>("extra")
                var userId = call.argument<String>("userId")
                if (userId == null) {
                    userId = "userId"
                }
                val activity = activityHolder.current
                // 先回复，再发请求：广告的结果走事件通道
                val reply = adCallReply(adId, activity != null)
                result.success(reply)
                if (reply == null && adId != null && activity != null) {
                    try {
                        if (extra != null) {
                            RewardAd.init(activity, adId, extra, userId)
                        } else {
                            RewardAd.init(activity, adId)
                        }
                    } catch (e: Exception) {
                        // 回复已经发出去了，这里只留一行日志
                        Log.w("ADFlutterPlugin", "激励广告请求异常", e)
                    }
                }
            }

            "interstitial" -> {
                val adId = call.argument<String>("adId")
                val activity = activityHolder.current
                // 先回复，再发请求：广告的结果走事件通道
                val reply = adCallReply(adId, activity != null)
                result.success(reply)
                if (reply == null && adId != null && activity != null) {
                    try {
                        UnifiedInterstitialAd.init(activity, adId)
                    } catch (e: Exception) {
                        // 回复已经发出去了，这里只留一行日志
                        Log.w("ADFlutterPlugin", "插屏广告请求异常", e)
                    }
                }
            }

            else -> result.notImplemented()
        }
    }


    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityHolder.current = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityHolder.current = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityHolder.current = binding.activity
    }

    override fun onDetachedFromActivity() {
        activityHolder.current = null
    }
}
