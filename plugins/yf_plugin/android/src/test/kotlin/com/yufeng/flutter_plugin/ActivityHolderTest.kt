package com.yufeng.flutter_plugin

import android.app.Activity
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import kotlin.test.Test
import kotlin.test.assertNull
import kotlin.test.assertSame
import org.mockito.Mockito

internal class ActivityHolderTest {
    private fun bindingOf(activity: Activity): ActivityPluginBinding {
        val b = Mockito.mock(ActivityPluginBinding::class.java)
        Mockito.`when`(b.activity).thenReturn(activity)
        return b
    }

    @Test
    fun 配置变化重建之后_持有的是新的Activity() {
        val plugin = ADFlutterPlugin()
        val old = Mockito.mock(Activity::class.java)
        val new = Mockito.mock(Activity::class.java)
        plugin.onAttachedToActivity(bindingOf(old))
        assertSame(old, plugin.activityHolder.current)
        plugin.onDetachedFromActivityForConfigChanges()
        assertNull(plugin.activityHolder.current)
        plugin.onReattachedToActivityForConfigChanges(bindingOf(new))
        assertSame(new, plugin.activityHolder.current)
    }

    @Test
    fun 离开Activity之后_不再持有() {
        val plugin = ADFlutterPlugin()
        plugin.onAttachedToActivity(bindingOf(Mockito.mock(Activity::class.java)))
        plugin.onDetachedFromActivity()
        assertNull(plugin.activityHolder.current)
    }
}
