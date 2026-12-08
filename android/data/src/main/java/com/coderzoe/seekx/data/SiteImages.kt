package com.coderzoe.seekx.data

import android.os.Build
import coil3.ImageLoader
import coil3.PlatformContext
import coil3.Uri
import coil3.annotation.ExperimentalCoilApi
import coil3.disk.DiskCache
import coil3.fetch.Fetcher
import coil3.gif.AnimatedImageDecoder
import coil3.gif.GifDecoder
import coil3.network.CacheStrategy
import coil3.network.ConcurrentRequestStrategy
import coil3.network.ConnectivityChecker
import coil3.network.NetworkClient
import coil3.network.NetworkFetcher
import coil3.network.NetworkHeaders
import coil3.network.NetworkRequest
import coil3.network.NetworkResponse
import coil3.network.cachecontrol.CacheControlCacheStrategy
import coil3.network.httpHeaders
import coil3.network.okhttp.asNetworkClient
import coil3.request.CachePolicy
import coil3.request.ImageRequest
import coil3.request.Options
import coil3.request.SuccessResult
import coil3.svg.SvgDecoder
import com.coderzoe.seekx.core.NodeSeek
import java.io.File
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import okhttp3.Call
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Request
import okio.Path.Companion.toOkioPath

/**
 * 显示站点图片用的加载器：和页面请求共用连接，Cookie 用当前账号那套网页数据的（http 给出现在的请求客户端），支持 SVG、动图和带透明背景的视频表情；请求照网页带上来源，http 的地址改用 https 去取。
 * 下载的图原样存进磁盘，头像和表情、别的图各存一份（[ImageCaches]）；存下的一直用，只有头像照站点给的有效期（[AvatarFreshness]）
 */
internal class SiteImages(private val http: () -> OkHttpClient, private val pacer: RequestPacer) {
    @Volatile private var created: Loader? = null
    private val versions = MutableStateFlow<Map<String, Int>>(emptyMap())

    /** 刷新过的图片地址和刷新了几次：界面把次数带进图片请求，刷新后正在显示的那张跟着换 */
    val refreshed: StateFlow<Map<String, Int>> = versions

    /** 整个 app 共用的一个加载器，第一次要时建好 */
    fun loader(context: PlatformContext): ImageLoader = loaded(context).images

    /**
     * 向站点核对这张图有没有换：要求不用中间的缓存，所以先领名额；换了就存下新的、记一次刷新，没变（站点回"没变"）也照样记一次；
     * 加载器还没建好时什么都不做
     */
    suspend fun refresh(url: String) {
        val loaded = created ?: return
        pacer.acquire(SiteWork.current(), page = false)
        val request = ImageRequest.Builder(loaded.context)
            .data(url)
            .memoryCachePolicy(CachePolicy.WRITE_ONLY)
            .httpHeaders(NetworkHeaders.Builder().set("Cache-Control", "no-cache").build())
            .build()
        if (loaded.images.execute(request) is SuccessResult) versions.update { it + (url to (it[url] ?: 0) + 1) }
    }

    /** 磁盘里存的图片占多少字节，两份加起来 */
    fun storedBytes(context: PlatformContext): Long = loaded(context).caches.size

    /** 扔掉内存和磁盘里存的图片 */
    fun clear(context: PlatformContext) {
        val loaded = loaded(context)
        loaded.images.memoryCache?.clear()
        loaded.caches.clear()
    }

    @Synchronized
    private fun loaded(context: PlatformContext): Loader = created ?: create(context).also { created = it }

    private fun create(context: PlatformContext): Loader {
        val imageHttp = ImageCalls(http) { chain ->
            val request = chain.request()
            val url = if (request.url.isHttps) request.url else request.url.newBuilder().scheme("https").build()
            chain.proceed(request.newBuilder().url(url).header("Referer", "${NodeSeek.BASE_URL}/").build())
        }
        val caches = ImageCaches(context.cacheDir)
        val images = ImageLoader.Builder(context)
            .components {
                add(SiteFetcher(imageHttp.asNetworkClient(), caches, ConnectivityChecker(context)))
                add(SvgDecoder.Factory())
                add(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) AnimatedImageDecoder.Factory() else GifDecoder.Factory())
                add(AlphaVideoDecoder.Factory())
            }
            .diskCache(null)
            .build()
        return Loader(context, images, caches)
    }
}

/** 图片请求：用 http 给出的现在的请求客户端加上 headers 发，换了账号就换成新的客户端 */
private class ImageCalls(private val http: () -> OkHttpClient, private val headers: Interceptor) : Call.Factory {
    /** 上次用的请求客户端，和加了 headers 的那个 */
    private var built: Pair<OkHttpClient, OkHttpClient>? = null

    override fun newCall(request: Request): Call = client().newCall(request)

    @Synchronized
    private fun client(): OkHttpClient {
        val now = http()
        built?.takeIf { it.first === now }?.let { return it.second }
        return now.newBuilder().addInterceptor(headers).build().also { built = now to it }
    }
}

/** 建好的加载器和它用的两份磁盘缓存 */
private class Loader(val context: PlatformContext, val images: ImageLoader, val caches: ImageCaches)

/**
 * 站点图片的两份磁盘缓存，按地址分：头像和表情各处反复用到、每个几十 KB，存一份留得久（[REUSED_IMAGE_CACHE_BYTES]）；
 * 别的图（帖子里的图、看大图、图床里的图）一张常有一两 MB、大多只看一次，另存一份（[PHOTO_CACHE_BYTES]），满了先删它们，不挤掉头像和表情
 */
private class ImageCaches(directory: File) {
    private val reused = cache(directory.resolve("images"), REUSED_IMAGE_CACHE_BYTES)
    private val photos = cache(directory.resolve("photos"), PHOTO_CACHE_BYTES)

    /** 这个地址的图存在哪一份 */
    fun forUrl(url: String): DiskCache = if (NodeSeek.isAvatarOrStickerUrl(url)) reused else photos

    val size: Long get() = reused.size + photos.size

    fun clear() {
        reused.clear()
        photos.clear()
    }

    private fun cache(directory: File, maxBytes: Long) = DiskCache.Builder().directory(directory.toOkioPath()).maxSizeBytes(maxBytes).build()
}

/** 站点图片的下载，和图片库自带的一样（同一张图同时要几次就各下各的，也是图片库的默认），只是按图的种类存进对应的那份磁盘缓存（[ImageCaches]），头像照站点给的有效期存 */
@OptIn(ExperimentalCoilApi::class)
private class SiteFetcher(private val client: NetworkClient, private val caches: ImageCaches, private val connectivity: ConnectivityChecker) : Fetcher.Factory<Uri> {
    private val freshness = AvatarFreshness()

    override fun create(data: Uri, options: Options, imageLoader: ImageLoader): Fetcher? {
        if (data.scheme != "http" && data.scheme != "https") return null
        val url = data.toString()
        return NetworkFetcher(url, options, lazyOf(client), lazyOf(caches.forUrl(url)), lazyOf(freshness), lazyOf(connectivity), lazyOf(ConcurrentRequestStrategy.UNCOORDINATED))
    }
}

/** 头像照站点给的有效期和核对标记存取，别的图存下就一直用 */
@OptIn(ExperimentalCoilApi::class)
private class AvatarFreshness : CacheStrategy {
    private val avatars = CacheControlCacheStrategy()

    override suspend fun read(cacheResponse: NetworkResponse, networkRequest: NetworkRequest, options: Options): CacheStrategy.ReadResult =
        strategy(networkRequest).read(cacheResponse, networkRequest, options)

    override suspend fun write(cacheResponse: NetworkResponse?, networkRequest: NetworkRequest, networkResponse: NetworkResponse, options: Options): CacheStrategy.WriteResult =
        strategy(networkRequest).write(cacheResponse, networkRequest, networkResponse, options)

    private fun strategy(request: NetworkRequest): CacheStrategy = if (NodeSeek.isAvatarUrl(request.url)) avatars else CacheStrategy.DEFAULT
}
