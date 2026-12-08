-keepattributes SourceFile,LineNumberTable
# Flutter
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class * extends io.flutter.plugin.common.FlutterPlugin { *; }
-keep class * implements io.flutter.plugin.common.FlutterPlugin { *; }
-dontwarn io.flutter.**

# ContentProvider / AndroidX startup providers that must not be obfuscated.
-keep class com.bytedance.sdk.openadsdk.TTFileProvider { public <init>(); }
-keep class android.support.v4.content.FileProvider { public <init>(); }
-keep class androidx.core.content.FileProvider { *; }
-keep class androidx.startup.InitializationProvider { *; }

# AndroidX
-keep class androidx.** { *; }
-dontwarn androidx.**
-dontwarn android.support.**

# Kotlin
-keep class kotlin.** { *; }
-dontwarn kotlin.**
-dontwarn kotlinx.**

# ByteDance open_ad_sdk / flutter_unionad. Missing optional classes inside the
# third-party SDK must not block R8; retain public SDK APIs used reflectively.
-keep class com.gstory.flutter_unionad.** { *; }
-keep class com.bytedance.sdk.openadsdk.** { *; }
-keep class com.bytedance.** { *; }
-keep class com.byazt.** { *; }
-keep class com.byakv.** { *; }
-keep class ms.bz.** { *; }
-keep class com.pangle.** { *; }
-dontwarn com.bytedance.**
-dontwarn com.bytedance.JProtect
-dontwarn com.bytedance.component.sdk.annotation.**
-dontwarn com.bytedance.framwork.core.sdkmonitor.**
-dontwarn com.bytedance.keva.**
-dontwarn com.byazt.**
-dontwarn com.byakv.**
-dontwarn ms.bz.**
-dontwarn com.pangle.**

# Other Flutter plugins that use reflection/JNI.
-keep class com.gstory.** { *; }
-keep class com.yalantis.ucrop.** { *; }
-keep class vn.hunghd.flutter.plugins.imagecropper.** { *; }
-dontwarn com.yalantis.ucrop.**

# Keep native method names for JNI.
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep model names when parsed reflectively.
-keep class **.*Model { *; }
-keep class com.shijieyulian.app.** { *; }

# Suppress missing annotation warnings from third-party libraries.
-dontwarn org.jetbrains.annotations.**
-dontwarn javax.annotation.**

# Adarea/YuFeng Flutter plugin and SDK (ads not showing in release without keep rules).
-keep class com.yufeng.** { *; }
-keep class com.yufeng.flutter_plugin.** { *; }
-keep class net.adarea.** { *; }
-dontwarn com.yufeng.**
-dontwarn net.adarea.**

# Ad-Mill / flutter_ads_plugin
-keep class com.hjad.ads.** { *; }
-keep class com.hj.ads.** { *; }
-keep class com.flutter.ads.** { *; }
-dontwarn com.hjad.**
-dontwarn com.hj.**

# OkHttp/Gson/RxJava used by ad SDKs
-keep class okhttp3.** { *; }
-keep class okio.** { *; }
-keep class com.google.gson.** { *; }
-keep class io.reactivex.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn javax.annotation.**
