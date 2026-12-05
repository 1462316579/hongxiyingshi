package com.yufeng.flutter_plugin

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

internal class InitOptionsTest {
    @Test
    fun 只有应用编号_其余用默认() {
        val o = InitOptions.from(mapOf("appId" to "333725"))
        assertNull(o.timeoutMillis)
        assertNull(o.noFillBackoff, "不传退避：不调开关，用库的默认值（1.2.2 起开）")
    }

    @Test
    fun 超时毫秒_Int和Long都认() {
        assertEquals(3000L, InitOptions.from(mapOf("timeoutMillis" to 3000)).timeoutMillis)
        assertEquals(3000L, InitOptions.from(mapOf("timeoutMillis" to 3000L)).timeoutMillis)
    }

    @Test
    fun 超时不是正数_不用() {
        assertNull(InitOptions.from(mapOf("timeoutMillis" to 0)).timeoutMillis)
        assertNull(InitOptions.from(mapOf("timeoutMillis" to -5)).timeoutMillis)
    }

    @Test
    fun 退避开关_布尔值照传_类型不对当没传() {
        assertEquals(true, InitOptions.from(mapOf("noFillBackoff" to true)).noFillBackoff)
        assertEquals(false, InitOptions.from(mapOf("noFillBackoff" to false)).noFillBackoff)
        assertNull(InitOptions.from(mapOf("noFillBackoff" to "true")).noFillBackoff)
    }

    @Test
    fun 参数不是Map_用默认() {
        assertEquals(InitOptions(null, null), InitOptions.from(null))
        assertEquals(InitOptions(null, null), InitOptions.from("x"))
    }

    @Test
    fun 类型不对_不抛异常_用默认() {
        assertNull(InitOptions.from(mapOf("timeoutMillis" to "3000")).timeoutMillis)
    }
}
