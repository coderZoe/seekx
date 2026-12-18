plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.coderzoe.seekx.data"
    // 在电脑上跑的测试里，安卓系统的方法（比如写日志）什么都不做
    testOptions.unitTests.isReturnDefaultValues = true
}

kotlin {
    compilerOptions {
        optIn.add("com.coderzoe.seekx.core.SiteAccess")
    }
}

dependencies {
    api(project(":core"))
    api(libs.coil.core)
    implementation(libs.coil.network.okhttp)
    implementation(libs.coil.network.cache.control)
    implementation(libs.coil.svg)
    implementation(libs.coil.gif)
    implementation(libs.okhttp)
    implementation(libs.conscrypt.android)
    implementation(libs.webkit)
    implementation(libs.exifinterface)
    implementation(libs.coroutines.android)
    implementation(libs.serialization.json)
    implementation(libs.lifecycle.process)
    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.coroutines.test)
    testImplementation(libs.robolectric)
}
