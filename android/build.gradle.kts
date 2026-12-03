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
