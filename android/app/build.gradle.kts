import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingPropertiesFile = providers.environmentVariable("CHAOS_ANDROID_SIGNING_PROPERTIES")
    .orNull
    ?.let(rootProject::file)
    ?: File(System.getProperty("user.home"), ".chaosstudio/android-sync/key.properties")
val signingProperties = Properties().apply {
    if (signingPropertiesFile.isFile) {
        signingPropertiesFile.inputStream().use(::load)
    }
}
val missingSigningProperties = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .filter { signingProperties.getProperty(it).isNullOrBlank() }
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        require(missingSigningProperties.isEmpty()) {
            "Configure the ChaosStudio release signing properties in ${signingPropertiesFile.absolutePath}. " +
                "Missing fields: ${missingSigningProperties.joinToString()}."
        }
    }
}

android {
    namespace = "com.chaosstudio.sync"
    compileSdk = flutter.compileSdkVersion
    // 本机 SDK 是手动解包的(没有 package.xml), AGP 的自动补装认不出来, 会去远端
    // 拉清单并卡住。写死已解包的这版, 直接用它。
    buildToolsVersion = "36.0.0"
    // 本工程没有原生代码, 但 Flutter 的 Gradle 插件在 ndkVersion 为空时会塞一条
    // 假的 externalNativeBuild.cmake(只为骗 AGP 去下载 NDK), 那条通道要用真的
    // NDK 工具链。本机 dl.google.com 不可达, NDK 是从腾讯镜像下的 r28c, 所以这里
    // 显式写死版本, 并由构建命令传 -Pflutter.installedNdkVersions 让插件认为它已
    // 安装, 从而完全不走 CMake。strip 任务需要这个 NDK 里的 llvm-strip。
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.chaosstudio.sync"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val studioRelease = signingConfigs.create("release") {
        storeFile = signingProperties.getProperty("storeFile")
            ?.let(signingPropertiesFile.parentFile::resolve)
        storePassword = signingProperties.getProperty("storePassword")
        keyAlias = signingProperties.getProperty("keyAlias")
        keyPassword = signingProperties.getProperty("keyPassword")
        storeType = "PKCS12"
    }

    buildTypes {
        release {
            signingConfig = studioRelease
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// Flutter's previous asset manifest cannot track a generated package added
// between Gradle builds. Track the bundle directory as a compilation input.
tasks.matching { it.name.startsWith("compileFlutterBuild") }.configureEach {
    inputs.dir(rootProject.projectDir.parentFile.resolve("assets/core_modules"))
}

flutter {
    source = "../.."
}

dependencies {
    // Lightweight HKDF and CCM primitives for the companion handshake.
    implementation("org.bouncycastle:bcprov-jdk18on:1.79")
}
