package com.yufeng.flutter_plugin

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.test.Test
import org.mockito.Mockito

/*
 * This demonstrates a simple unit test of the Kotlin portion of this plugin's implementation.
 *
 * Once you have built the plugin's example app, you can run these tests from the command
 * line by running `./gradlew testDebugUnitTest` in the `example/android/` directory, or
 * you can run them directly from IDEs that support JUnit such as Android Studio.
 */

internal class ADFlutterPluginTest {
  @Test
  fun onMethodCall_getPlatformVersion_returnsExpectedValue() {
    val plugin = ADFlutterPlugin()

    val call = MethodCall("getPlatformVersion", null)
    val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
    plugin.onMethodCall(call, mockResult)

    Mockito.verify(mockResult).success("Android " + android.os.Build.VERSION.RELEASE)
  }

  @Test
  fun 插屏_广告位为空_立即回复一次说明() {
    val plugin = ADFlutterPlugin()
    val r: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
    plugin.onMethodCall(MethodCall("interstitial", mapOf<String, Any?>("adId" to null)), r)
    Mockito.verify(r, Mockito.times(1)).success("广告位ID不能为空")
    Mockito.verifyNoMoreInteractions(r)
  }

  @Test
  fun 激励_没有Activity_立即回复一次说明() {
    val plugin = ADFlutterPlugin()   // 新建的插件没有挂上 Activity
    val r: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
    plugin.onMethodCall(MethodCall("reward", mapOf("adId" to "a")), r)
    Mockito.verify(r, Mockito.times(1)).success("当前没有可用的 Activity")
    Mockito.verifyNoMoreInteractions(r)
  }
}
