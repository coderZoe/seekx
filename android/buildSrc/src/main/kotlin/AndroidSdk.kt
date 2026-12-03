import org.gradle.api.GradleException
import org.gradle.api.file.Directory
import org.gradle.api.provider.Provider
import org.gradle.api.provider.ProviderFactory
import java.io.File
import java.util.Properties

/** 安卓 SDK 里编译版本那一份平台的 api-versions.xml（每个类和方法从哪个 API 起有）；SDK 的位置和 AGP 一样找：先看根目录 local.properties 的 sdk.dir，再看 ANDROID_HOME */
fun androidApiVersions(root: Directory, providers: ProviderFactory, compileSdk: Provider<Int>): Provider<File> {
    val local = providers.fileContents(root.file("local.properties")).asText.map { Properties().apply { load(it.reader()) }.getProperty("sdk.dir") }
    return local.orElse(providers.environmentVariable("ANDROID_HOME")).zip(compileSdk) { sdk, level ->
        val platform = File(sdk, "platforms").listFiles().orEmpty().firstOrNull { it.name == "android-$level" || it.name.startsWith("android-$level.") }
            ?: throw GradleException("安卓 SDK $sdk 里没有 android-$level 平台")
        File(platform, "data/api-versions.xml")
    }.orElse(providers.provider { throw GradleException("找不到安卓 SDK：local.properties 里没有 sdk.dir，也没有设 ANDROID_HOME") })
}
