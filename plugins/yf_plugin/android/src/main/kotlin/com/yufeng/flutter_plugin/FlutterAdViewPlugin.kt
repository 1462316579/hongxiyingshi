package com.yufeng.flutter_plugin

import com.yufeng.flutter_plugin.banner.BannerAdViewFactory
import com.yufeng.flutter_plugin.epressNativeView.ExpressNativeViewFactory
import com.yufeng.flutter_plugin.epressNativeView.NativeUnifiedViewFactory
import com.yufeng.flutter_plugin.splash.SplashAdViewFactory
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding

object FlutterAdViewPlugin {
    /** 在引擎挂上时注册一次。工厂不带 Activity，每次创建视图时从 activityHolder 取当前的那个。 */
    internal fun registerWith(binding: FlutterPluginBinding, activityHolder: ActivityHolder){
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.bannerAdView,
            BannerAdViewFactory(binding.binaryMessenger, activityHolder)
        )
        //注册splash广告
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.splashAdView,
            SplashAdViewFactory(binding.binaryMessenger, activityHolder)
        )
        //注册信息流广告
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.nativeAdView,
            ExpressNativeViewFactory(binding.binaryMessenger, activityHolder)
        )
        //注册贴片广告
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.nativeUnifiedAD,
            NativeUnifiedViewFactory(binding.binaryMessenger, activityHolder)
        )

      /*  //注册激励广告
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.rewardAdView,
            RewardAdViewFactory(binding.binaryMessenger, activity)
        )
        //注册插屏广告（全屏）
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.fullUnifiedInterstitialAD,
            FullUnifiedInterstitialAdViewFactory(binding.binaryMessenger, activity)
        )
        //注册插屏广告（半屏）
        binding.platformViewRegistry.registerViewFactory(
            FlutterAdConfig.halfUnifiedInterstitialAdView,
            HalfUnifiedInterstitialAdViewFactory(binding.binaryMessenger, activity)
        )*/
    }
}
