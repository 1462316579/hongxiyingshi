package com.yufeng.flutter_plugin

/**
 * 激励、插屏调用后立即回复 Dart 的内容（插件 1.2.0 起，原来大多数情况下不回复，Dart 的 await 会一直挂着）。
 *
 * null 表示已经开始请求，广告的结果走事件通道；字符串表示没有发请求，内容是原因。
 * 广告位是空字符串时照旧发请求，由库回调错误，与原来一样。
 */
internal fun adCallReply(adId: String?, hasActivity: Boolean): String? = when {
    adId == null -> "广告位ID不能为空"
    !hasActivity -> NO_ACTIVITY_MESSAGE
    else -> null
}
