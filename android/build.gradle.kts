allprojects {
    repositories {
        // 雨枫/Adarea 广告 SDK（优先，避免镜像 502 时中断解析）
        maven {
            credentials {
                username = "6b0448e88cddda95c4b75fdd"
                password = "u9U6Gr[C-U)a"
            }
            url = uri("https://packages.aliyun.com/6235de0baf0e54de5e6673ef/maven/yufeng")
            content {
                includeGroupByRegex("net\\.adarea.*")
            }
        }
        // 国内/镜像优先，避免 Maven Central 429 限流
        maven("https://maven.aliyun.com/repository/public")
        maven("https://maven.aliyun.com/repository/google")
        maven("https://maven.aliyun.com/repository/central")
        maven("https://maven.aliyun.com/repository/gradle-plugin")
        maven("https://mirrors.cloud.tencent.com/nexus/repository/maven-public/")
        maven("https://repo.huaweicloud.com/repository/maven/")
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        google()
        mavenCentral()
        // 穿山甲 (Flutter UnionAd) 需要的专用仓库
        maven("https://artifact.bytedance.com/repository/pangle")
        maven("https://artifact.bytedance.com/repository/Volcengine/")
        maven("https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_support/")
        // Ad-Mill/HJ 聚合广告 SDK 本地 AAR
        flatDir {
            dirs(file(project(":flutter_ads_plugin").projectDir.resolve("libs")))
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// Resolve duplicate Pangle/open_ad_sdk classes from multiple ad SDKs.
subprojects {
    configurations.all {
        exclude(group = "com.pangle_beta.cn", module = "mediation-sdk")
    }
}
// flutter_unionad 2.2.9 的 AAR 仍按 compileSdk 31 发布，但其依赖要求 >=34。
// 这里在 Android 库插件应用后、项目评估完成前强制 compileSdk 34，避免 checkReleaseAarMetadata 报错。
subprojects {
    // Android Lint on JDK17 has a known crash (NoSuchMethodError List.removeLast) in some plugins.
    // Release packaging should not be blocked by lintVital; compilation and signing still run.
    tasks.matching { it.name == "lintVitalAnalyzeRelease" || it.name == "lintVitalRelease" }.configureEach {
        enabled = false
    }

    if (name == "flutter_unionad") {
        project.afterEvaluate {
            val androidExtension = project.extensions.findByName("android")
            if (androidExtension is com.android.build.gradle.BaseExtension) {
                androidExtension.compileSdkVersion(34)
            }
        }
    }
    // mobile_scanner 自身 compileSdk 较低，但其 camera 依赖要求 compileSdk >= 34。
    if (name == "mobile_scanner") {
        project.afterEvaluate {
            val androidExtension = project.extensions.findByName("android")
            if (androidExtension is com.android.build.gradle.BaseExtension) {
                androidExtension.compileSdkVersion(36)
            }
        }
    }
    project.evaluationDependsOn(":app")
}

// ---------------------------------------------------------------------------
// media_kit (libmpv) 原生依赖默认从 GitHub Releases 下载，国内网络经常超时/断流。
// 构建前先用国内 GitHub 加速镜像下载到插件缓存目录，插件校验 MD5 后直接复用。
// ---------------------------------------------------------------------------
val mediaKitVersion = "v1.1.7"
val mediaKitJars = mapOf(
    "default-arm64-v8a.jar" to "83df25b61193af8fa815e373143ac9af",
    "default-armeabi-v7a.jar" to "22e21526fefc0a2b8f17adbec9f57590",
    "default-x86_64.jar" to "6fa26bf0459b11f1c0b0dbc29e5b940d",
    "default-x86.jar" to "0d742b756dc9d1fcd84ea271d8b68f32",
)
val mediaKitCacheDir = newBuildDir.dir("media_kit_libs_android_video/$mediaKitVersion")

fun md5Hex(file: java.io.File): String {
    val digest = java.security.MessageDigest.getInstance("MD5")
    file.inputStream().use { input ->
        val buf = ByteArray(64 * 1024)
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            digest.update(buf, 0, n)
        }
    }
    return digest.digest().joinToString("") { "%02x".format(it) }
}

tasks.register("seedMediaKitJars") {
    description = "Download media_kit libmpv Android jars through domestic mirrors"
    val cacheDir = mediaKitCacheDir.asFile
    doLast {
        cacheDir.mkdirs()
        val mirrors = listOf(
            "https://ghfast.top/",
            "https://ghproxy.net/",
            "https://gh-proxy.com/",
            "",
        )
        mediaKitJars.forEach { (name, expected) ->
            val dest = java.io.File(cacheDir, name)
            if (dest.exists() && md5Hex(dest) == expected) {
                println("[media_kit] cache hit: $name")
                return@forEach
            }
            if (dest.exists()) dest.delete()
            val base =
                "https://github.com/media-kit/libmpv-android-video-build/releases/download/$mediaKitVersion/$name"
            var lastError: Exception? = null
            for (prefix in mirrors) {
                val tmp = java.io.File(cacheDir, "$name.part")
                try {
                    println("[media_kit] downloading $name via ${prefix.ifEmpty { "github" }}")
                    java.net.URL(prefix + base).openStream().use { input ->
                        tmp.outputStream().use { output -> input.copyTo(output) }
                    }
                    if (md5Hex(tmp) != expected) throw IllegalStateException("MD5 mismatch")
                    if (!tmp.renameTo(dest)) {
                        tmp.copyTo(dest, overwrite = true)
                        tmp.delete()
                    }
                    println("[media_kit] ok: $name")
                    return@forEach
                } catch (e: Exception) {
                    lastError = e
                    tmp.delete()
                    println("[media_kit] failed via ${prefix.ifEmpty { "github" }}: ${e.message}")
                }
            }
            throw GradleException("media_kit 依赖下载失败: $name (${lastError?.message})")
        }
    }
}

gradle.projectsEvaluated {
    project(":media_kit_libs_android_video").tasks
        .matching { it.name == "downloadDependencies" }
        .configureEach {
            dependsOn(rootProject.tasks.named("seedMediaKitJars"))
        }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
