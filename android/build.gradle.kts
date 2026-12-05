allprojects {
    repositories {
        // 国内镜像优先（Aliyun），加速/避免访问境外 Maven 源
        maven("https://maven.aliyun.com/repository/public")
        maven("https://maven.aliyun.com/repository/google")
        maven("https://maven.aliyun.com/repository/central")
        maven("https://maven.aliyun.com/repository/gradle-plugin")
        google()
        mavenCentral()
        // 穿山甲 (Flutter UnionAd) 需要的专用仓库
        maven("https://artifact.bytedance.com/repository/pangle")
        maven("https://artifact.bytedance.com/repository/Volcengine/")
        // 雨枫/Adarea 广告 SDK
        maven("https://dl-maven-android.mintegral.com/repository/mbridge_android_sdk_support/")
        maven {
            credentials {
                username = "6b0448e88cddda95c4b75fdd"
                password = "u9U6Gr[C-U)a"
            }
            url = uri("https://packages.aliyun.com/6235de0baf0e54de5e6673ef/maven/yufeng")
        }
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
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
