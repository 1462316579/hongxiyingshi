package com.yufeng.flutter_plugin

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

internal class AdCallReplyTest {
    @Test
    fun 广告位为空_回复说明() {
        assertEquals("广告位ID不能为空", adCallReply(null, true))
    }

    @Test
    fun 广告位是空串_照旧发请求_由库回调错误() {
        assertNull(adCallReply("", true))
    }

    @Test
    fun 没有Activity_回复说明() {
        assertEquals("当前没有可用的 Activity", adCallReply("a", false))
    }

    @Test
    fun 正常_回复null表示已经开始请求() {
        assertNull(adCallReply("a", true))
    }
}
