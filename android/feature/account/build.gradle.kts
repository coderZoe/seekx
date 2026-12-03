plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.coderzoe.seekx.feature.account"
    buildFeatures.compose = true
}

dependencies {
    implementation(project(":data"))
    implementation(project(":editor"))
    implementation(project(":ui"))
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons.core)
    implementation(libs.activity.compose)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.lifecycle.viewmodel.compose)
    implementation(libs.coil.compose)
    // Google Play 的应用内更新（检查更新、后台下载），不开源，不列进开源许可
    implementation(libs.play.app.update.ktx)
}
