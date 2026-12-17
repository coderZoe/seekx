import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

java {
    sourceCompatibility = JavaVersion.VERSION_21
    targetCompatibility = JavaVersion.VERSION_21
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_21
        optIn.add("com.coderzoe.seekx.core.SiteAccess")
    }
}

dependencies {
    implementation(libs.jsoup)
    implementation(libs.serialization.json)
    implementation(libs.commonmark)
    implementation(libs.commonmark.gfm.tables)
    implementation(libs.commonmark.gfm.strikethrough)
    compileOnly(libs.jspecify)
    testImplementation(libs.junit)
    testImplementation(kotlin("test"))
}

/** 打包 core 前查它有没有调用安卓 minSdk 上没有的系统方法 */
val checkMinSdkApis = tasks.register<MinSdkApiCheck>("checkMinSdkApis") {
    classes.from(sourceSets.main.get().output.classesDirs)
    apiVersions.fileProvider(androidApiVersions(rootProject.layout.projectDirectory, providers, libs.versions.compileSdk.map(String::toInt)))
    minSdk.set(libs.versions.minSdk.map(String::toInt))
    report.set(layout.buildDirectory.file("reports/min-sdk-apis.txt"))
}

tasks.jar { dependsOn(checkMinSdkApis) }
tasks.check { dependsOn(checkMinSdkApis) }
