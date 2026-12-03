import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

/** 正式版的签名：keystore.properties 里写的密钥文件、别名和密码，没有这个文件时正式版不签名 */
val releaseKey = rootProject.file("keystore.properties").takeIf { it.isFile }?.let { file -> Properties().apply { file.reader().use { load(it) } } }

android {
    namespace = "com.coderzoe.seekx"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        applicationId = "com.coderzoe.seekx"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"

        // 只打包手机用的两种架构：Conscrypt 的原生库每种两三 MB
        ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a") }
    }

    signingConfigs {
        releaseKey?.let { key ->
            create("release") {
                storeFile = rootProject.file(key.getProperty("storeFile"))
                storePassword = key.getProperty("storePassword")
                keyAlias = key.getProperty("keyAlias")
                keyPassword = key.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.findByName("release")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }

    buildFeatures.compose = true

    // 生成 BuildConfig，关于页的版本从这里取
    buildFeatures.buildConfig = true

    // 调用了 minSdk 上没有的系统方法时编不过正式版，各模块的代码一起查
    lint {
        checkDependencies = true
        fatal += "NewApi"
    }
}

dependencies {
    implementation(project(":data"))
    implementation(project(":ui"))
    implementation(project(":feature:home"))
    implementation(project(":feature:post"))
    implementation(project(":feature:account"))
    implementation(project(":feature:messages"))
    implementation(project(":feature:profile"))
    implementation(project(":feature:lottery"))
    implementation(project(":feature:newpost"))
    implementation(project(":feature:imagehost"))

    implementation(platform(libs.compose.bom))
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons.core)
    implementation(libs.activity.compose)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.lifecycle.viewmodel.navigation3)
    implementation(libs.navigation3.runtime)
    implementation(libs.navigation3.ui)
    implementation(libs.coil.compose)
}
