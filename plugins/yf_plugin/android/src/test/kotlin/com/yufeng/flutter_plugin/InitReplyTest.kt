package com.yufeng.flutter_plugin

import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CountDownLatch
import java.util.concurrent.CyclicBarrier
import java.util.concurrent.TimeUnit
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import org.mockito.Mockito

/*
 * init 只回复一次：库的初始化回调可能来多次（先失败、超时后再失败，或者超时之后又成功），
 * 也可能来自不同的线程。同一次 init 调用只能向 Dart 侧回复一次，否则 Flutter 会抛
 * IllegalStateException: Reply already submitted，应用闪退。
 *
 * 运行：先用 flutter 把示例工程构建一次（gradlew 被忽略规则排除，构建时才生成），
 * 然后在 example/android/ 下执行 gradlew :yf_plugin:testDebugUnitTest
 *
 * 这些测试直接调用 handleInit，证明的是 InitReply.kt 的逻辑；
 * ADFlutterPlugin 里 init 分支的接线要靠真机验证。
 */
internal class InitReplyTest {
    private fun newResult(): MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)

    @Test
    fun 成功_回复一次true() {
        val r = newResult()
        handleInit("333725", r, SdkInit { _, onDone -> onDone(true) })
        Mockito.verify(r, Mockito.times(1)).success(true)
        Mockito.verifyNoMoreInteractions(r)
    }

    @Test
    fun 失败之后超时再失败_只回复一次() {
        val r = newResult()
        handleInit("333725", r, SdkInit { _, onDone -> onDone(false); onDone(false) })
        Mockito.verify(r, Mockito.times(1)).success(false)
        Mockito.verifyNoMoreInteractions(r)
    }

    @Test
    fun 先失败后成功_只回复第一次的失败() {
        val r = newResult()
        handleInit("333725", r, SdkInit { _, onDone -> onDone(false); onDone(true) })
        Mockito.verify(r, Mockito.times(1)).success(false)
        Mockito.verifyNoMoreInteractions(r)
    }

    @Test
    fun appId为空_回复false且不调用SDK() {
        for (bad in listOf(null, "", "   ")) {
            val r = newResult()
            var called = false
            handleInit(bad, r, SdkInit { _, _ -> called = true })
            assertFalse(called)
            Mockito.verify(r, Mockito.times(1)).success(false)
            Mockito.verifyNoMoreInteractions(r)
        }
    }

    @Test
    fun SDK同步抛异常_回复false() {
        val r = newResult()
        handleInit("333725", r, SdkInit { _, _ -> throw IllegalStateException("boom") })
        Mockito.verify(r, Mockito.times(1)).success(false)
        Mockito.verifyNoMoreInteractions(r)
    }

    @Test
    fun 回调之后又抛异常_不回复第二次() {
        val r = newResult()
        handleInit("333725", r, SdkInit { _, onDone -> onDone(true); throw IllegalStateException("boom") })
        Mockito.verify(r, Mockito.times(1)).success(true)
        Mockito.verifyNoMoreInteractions(r)
    }

    @Test
    fun 多个线程同时回调_只回复一次() {
        // 跑很多轮，每轮用栅栏让 8 个线程在同一时刻回调。只跑一轮的话，
        // 「先判断、后置位」这种不是原子操作的写法也常常能蒙混过去。
        repeat(300) {
            val r = newResult()
            val barrier = CyclicBarrier(8)
            val finished = CountDownLatch(8)
            handleInit("333725", r, SdkInit { _, onDone ->
                repeat(8) { i ->
                    Thread {
                        barrier.await(5, TimeUnit.SECONDS)
                        onDone(i % 2 == 0)
                        finished.countDown()
                    }.start()
                }
            })
            assertTrue(finished.await(10, TimeUnit.SECONDS))
            Mockito.verify(r, Mockito.times(1)).success(Mockito.any())
            Mockito.verifyNoMoreInteractions(r)
        }
    }

    @Test
    fun 库一直不回调_不回复() {
        val r = newResult()
        handleInit("333725", r, SdkInit { _, _ -> })
        Mockito.verifyNoInteractions(r)
    }
}
