package com.yufeng.flutter_plugin

import android.app.Activity

/** 取不到可用的 Activity 时给 Dart 的说明：广告视图的 onError（code 为 0）、激励和插屏的立即回复都用它。 */
internal const val NO_ACTIVITY_MESSAGE = "当前没有可用的 Activity"

/**
 * 插件持有的宿主 Activity：挂上、配置变化重建时更新，离开时清空。
 *
 * 视图工厂每次创建视图时取它，而不是在注册时记住一个：宿主 Activity 因配置变化重建之后，
 * 新建的广告视图拿到的是新的那个。每个插件实例一份，多个 Flutter 引擎同时存在时互不干扰。
 */
internal class ActivityHolder {
    @Volatile
    var current: Activity? = null
}
