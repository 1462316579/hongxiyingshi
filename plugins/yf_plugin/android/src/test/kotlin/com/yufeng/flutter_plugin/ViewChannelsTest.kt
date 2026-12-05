package com.yufeng.flutter_plugin

import kotlin.test.Test
import kotlin.test.assertEquals

internal class ViewChannelsTest {
    private val base = "com.yufeng.flutter_plugin/BannerAdView"

    @Test
    fun 带编号_通道名加上编号() {
        assertEquals("$base/12", ViewChannels.nameFor(base, mapOf("channelId" to 12, "adId" to "a")))
    }

    @Test
    fun 编号是Long也认() {
        assertEquals("$base/12", ViewChannels.nameFor(base, mapOf("channelId" to 12L)))
    }

    @Test
    fun 没有编号_退回共用的名字() {
        assertEquals(base, ViewChannels.nameFor(base, mapOf("adId" to "a")))
        assertEquals(base, ViewChannels.nameFor(base, null))
    }

    @Test
    fun 编号不是数字_退回共用的名字() {
        assertEquals(base, ViewChannels.nameFor(base, mapOf("channelId" to "12")))
    }
}
