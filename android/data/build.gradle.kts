plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.coderzoe.seekx.data"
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
}
