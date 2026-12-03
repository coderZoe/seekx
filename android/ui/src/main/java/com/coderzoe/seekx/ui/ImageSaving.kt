package com.coderzoe.seekx.ui

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import coil3.SingletonImageLoader
import coil3.request.CachePolicy
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.toBitmap
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okio.BufferedSource
import okio.buffer
import okio.sink
import java.io.File
import java.io.IOException
import java.io.OutputStream

/** 相册里放 app 保存的图片的文件夹 */
private const val ALBUM = "SeekX"

/** 认格式要看文件开头多少个字节 */
private const val HEAD_BYTES = 16L

/** 相册认得、按原文件保存的图片格式 */
private enum class SavedFormat(val mime: String, val extension: String) {
    Jpeg("image/jpeg", "jpg"), Png("image/png", "png"), Gif("image/gif", "gif"), Webp("image/webp", "webp"),
    Bmp("image/bmp", "bmp"), Heif("image/heif", "heic"), Avif("image/avif", "avif"),
}

/** 存图到相册前要不要先申请"写入存储"权限，安卓 9 及以下要 */
internal fun needsStoragePermission(context: Context): Boolean =
    Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
        context.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED

/** 打开本 app 在系统设置里的页面，用户在那里打开存储权限；打不开时返回 false */
internal fun openAppSettings(context: Context): Boolean = try {
    context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)))
    true
} catch (_: ActivityNotFoundException) {
    false
}

/** 存图的结果：存好了、图没下载下来、存进相册没成 */
internal enum class SaveResult { Saved, NotDownloaded, NotWritten }

/** 存图的结果给用户的提示 */
internal fun SaveResult.toast(): Toast = when (this) {
    SaveResult.Saved -> Toast.done("已保存到相册")
    SaveResult.NotDownloaded -> Toast.failed("图片没有下载下来，没能保存")
    SaveResult.NotWritten -> Toast.failed("没能存进相册")
}

/** 把 url 这张图存进相册的 [ALBUM] 文件夹：存图片原来的文件，从图片加载器的磁盘缓存里拿、没有就先下载，相册认不出的格式存成 PNG */
internal suspend fun saveToGallery(context: Context, url: String): SaveResult = withContext(Dispatchers.IO) {
    val loader = SingletonImageLoader.get(context)
    val result = loader.execute(ImageRequest.Builder(context).data(url).memoryCachePolicy(CachePolicy.DISABLED).build())
    if (result !is SuccessResult) return@withContext SaveResult.NotDownloaded
    val name = "${ALBUM}_${System.currentTimeMillis()}"
    val cache = loader.diskCache
    val written = try {
        val original = cache?.openSnapshot(url)?.use { snapshot ->
            val format = cache.fileSystem.read(snapshot.data) { formatOf(peek()) } ?: return@use null
            write(context, "$name.${format.extension}", format.mime) { out ->
                cache.fileSystem.source(snapshot.data).buffer().use { source -> out.sink().buffer().use { it.writeAll(source) } }
            }
        }
        original ?: write(context, "$name.png", SavedFormat.Png.mime) { out -> result.image.toBitmap().compress(Bitmap.CompressFormat.PNG, 100, out) }
    } catch (_: IOException) {
        false
    }
    if (written) SaveResult.Saved else SaveResult.NotWritten
}

/** 按文件开头的几个字节认格式，认不出时为 null */
private fun formatOf(source: BufferedSource): SavedFormat? {
    source.request(HEAD_BYTES)
    val head = source.buffer.snapshot().toByteArray()
    fun at(offset: Int, text: String) = head.size >= offset + text.length && text.indices.all { head[offset + it] == text[it].code.toByte() }
    return when {
        head.size >= 3 && head[0] == 0xFF.toByte() && head[1] == 0xD8.toByte() && head[2] == 0xFF.toByte() -> SavedFormat.Jpeg
        head.isNotEmpty() && head[0] == 0x89.toByte() && at(1, "PNG") -> SavedFormat.Png
        at(0, "GIF8") -> SavedFormat.Gif
        at(0, "RIFF") && at(8, "WEBP") -> SavedFormat.Webp
        at(0, "BM") -> SavedFormat.Bmp
        at(4, "ftypavif") || at(4, "ftypavis") -> SavedFormat.Avif
        at(4, "ftyp") && listOf("heic", "heix", "hevc", "heim", "heis", "mif1", "msf1").any { at(8, it) } -> SavedFormat.Heif
        else -> null
    }
}

/** 在相册里建一个叫 name 的文件，用 fill 写进内容。没写完就删掉，不在相册里留下半个文件 */
private fun write(context: Context, name: String, mime: String, fill: (OutputStream) -> Unit): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return writeFile(context, name, mime, fill)
    val resolver = context.contentResolver
    val values = ContentValues().apply {
        put(MediaStore.Images.Media.DISPLAY_NAME, name)
        put(MediaStore.Images.Media.MIME_TYPE, mime)
        put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/$ALBUM")
        put(MediaStore.Images.Media.IS_PENDING, 1)
    }
    val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values) ?: return false
    try {
        val out = resolver.openOutputStream(uri) ?: throw IOException("相册不让写")
        out.use(fill)
        resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        return true
    } catch (e: Throwable) {
        resolver.delete(uri, null, null)
        throw e
    }
}

/** 安卓 9 及以下：直接写进"图片"目录下的 [ALBUM] 文件夹，再告诉相册来收录，要先有存储权限 */
@Suppress("DEPRECATION")
private fun writeFile(context: Context, name: String, mime: String, fill: (OutputStream) -> Unit): Boolean {
    val folder = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), ALBUM)
    if (!folder.isDirectory && !folder.mkdirs()) return false
    val file = File(folder, name)
    try {
        file.outputStream().use(fill)
    } catch (e: Throwable) {
        file.delete()
        throw e
    }
    MediaScannerConnection.scanFile(context, arrayOf(file.path), arrayOf(mime), null)
    return true
}
