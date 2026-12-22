package com.coderzoe.seekx.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import okhttp3.ConnectionPool
import okhttp3.OkHttpClient
import java.net.InetAddress

/** app 的请求走哪条路 */
internal sealed interface Route {
    /** 免代理直连：被拦的站点连 Cloudflare 节点 node，握手用 ECH 加密域名 */
    data class Direct(val node: InetAddress) : Route

    /** 走 App 代理 server */
    data class Proxy(val server: ProxyServer) : Route

    /** 照系统网络，手机开着代理/VPN 时就经过它 */
    data object System : Route
}

/**
 * app 的请求怎么连出去，由 [NetworkConfig] 用 [switchTo] 定：直连交给 [DirectConnection]，App 代理交给 [AppProxy]，别的照系统网络。
 * 站点请求的 OkHttp 客户端都用 [applyTo] 配，共用一个连接池；换了路时之后建的连接照新的走，空闲连接在后台线程关掉（关加密连接要往网络上写）
 */
internal class Connections(val direct: DirectConnection, val proxy: AppProxy, private val scope: CoroutineScope) {
    private val pool = ConnectionPool()

    /** 现在走的路 */
    @Volatile var route: Route = Route.System
        private set

    @Synchronized
    fun switchTo(next: Route) {
        if (route == next) return
        route = next
        direct.node = (next as? Route.Direct)?.node
        proxy.use((next as? Route.Proxy)?.server)
        scope.launch(Dispatchers.IO) { pool.evictAll() }
    }

    /** 网页和原生请求走不走同一条路：直连只管原生请求，网页照系统网络连；走 App 代理时，WebView 不支持设代理就不经它 */
    val pagesFollowRoute: Boolean
        get() = when (route) {
            is Route.System -> true
            is Route.Direct -> false
            is Route.Proxy -> proxy.reachesPages
        }

    fun applyTo(builder: OkHttpClient.Builder): OkHttpClient.Builder = builder
        .connectionPool(pool)
        .dns(direct.dns)
        .sslSocketFactory(direct.socketFactory, direct.tls.trustManager)
        .proxySelector(proxy.selector)
        .proxyAuthenticator(proxy.authenticator)
        .tellNeverReached()
        .addInterceptor(direct.watch)
}
