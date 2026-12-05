package com.yufeng.flutter_plugin

/**
 * 每个广告视图的独立通道名。
 *
 * Dart 组件在创建原生视图之前就注册好自己的通道，编号由 Dart 生成、放进创建参数的 channelId；
 * 原生视图按同一个编号起通道名。这样原生视图在构造期间同步发出的事件（onLoaded，或前置检查、
 * 上游未就绪时的 onError）也能送到对的组件，同一页的多个同类视图互不串事件。
 */
internal object ViewChannels {
    const val KEY = "channelId"

    /** 创建参数里有数字型的 channelId 时返回 "<base>/<编号>"，否则返回 base（原来的共用名字，兼容没带编号的调用方）。 */
    fun nameFor(base: String, params: Map<*, *>?): String {
        val id = (params?.get(KEY) as? Number)?.toLong() ?: return base
        return "$base/$id"
    }
}
