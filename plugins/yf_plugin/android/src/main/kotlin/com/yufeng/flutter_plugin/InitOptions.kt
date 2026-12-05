package com.yufeng.flutter_plugin

/**
 * initSdk 的可选参数（插件 1.2.0 起）。
 *
 * Dart 侧只在传了 timeout 时带 timeoutMillis（整数毫秒），只在传了 noFillBackoff 时带 noFillBackoff（1.2.2 起 true、false 都照传）。
 * noFillBackoff 为空表示没传：不调库的开关，用库的默认值（1.2.2 起开启）。
 */
internal data class InitOptions(val timeoutMillis: Long?, val noFillBackoff: Boolean?) {
    companion object {
        /** args 是 MethodCall 的参数；不是 Map、缺键、类型不对，都用默认值，不抛异常。超时只认正数。 */
        fun from(args: Any?): InitOptions {
            val map = args as? Map<*, *> ?: return InitOptions(null, null)
            // Dart 的 int 到原生可能是 Integer，也可能是 Long
            val timeout = (map["timeoutMillis"] as? Number)?.toLong()?.takeIf { it > 0 }
            return InitOptions(timeout, map["noFillBackoff"] as? Boolean)
        }
    }
}
