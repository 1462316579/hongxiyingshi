package com.yufeng.flutter_plugin

import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/** 把同一次调用的多次回复收敛成一次。线程安全。 */
internal class ReplyOnce(private val result: MethodChannel.Result) {
    private val replied = AtomicBoolean(false)

    /** 第一次调用把 value 交给 result.success 并返回 true；之后的调用什么都不做，返回 false。 */
    fun success(value: Any?): Boolean {
        if (!replied.compareAndSet(false, true)) {
            return false
        }
        result.success(value)
        return true
    }
}

/** 库的初始化入口的抽象，便于不依赖安卓做测试。 */
internal fun interface SdkInit {
    /** onDone 可能被调用零次、一次或多次，可能来自任意线程；start 自己也可能同步抛异常。 */
    fun start(appId: String, onDone: (Boolean) -> Unit)
}

/**
 * 处理一次 init 调用：result 最多收到一次回复，值只会是 true 或 false，绝不向外抛异常。
 *
 * 库在初始化失败之后，超时任务还会再回调一次失败；超时之后上游才就绪时，还可能再回调成功。
 * Flutter 不允许对同一次调用回复两次（IllegalStateException: Reply already submitted），
 * 所以只把第一次的结果交给 Dart 侧。
 */
internal fun handleInit(appId: String?, result: MethodChannel.Result, sdk: SdkInit) {
    val reply = ReplyOnce(result)
    if (appId.isNullOrBlank()) {
        reply.success(false)
        return
    }
    try {
        sdk.start(appId) { ok -> reply.success(ok) }
    } catch (e: Exception) {
        reply.success(false)
    }
}
