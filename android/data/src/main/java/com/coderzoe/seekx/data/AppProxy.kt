package com.coderzoe.seekx.data

import android.webkit.HttpAuthHandler
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewFeature
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import okhttp3.Authenticator
import java.io.IOException
import java.net.Proxy
import java.net.ProxySelector
import java.net.SocketAddress
import java.net.URI
import kotlin.coroutines.resume

private const val PROXY_AUTHORIZATION = "Proxy-Authorization"

/**
 * App 代理：只给这个 app 用的代理，开着时 app 的请求和网页都交给本机转发 [ProxyRelay]，由它连代理。
 * 原生请求经 [selector] 接到转发上、由 [authenticator] 带上口令；网页由 WebView 的代理设置接到转发上，转发要的口令由 [answer] 替网页回答。
 * 不开时原生请求照系统的代理设置，网页的代理设置清掉
 */
internal class AppProxy(scope: CoroutineScope) {
    /** 网页能不能走 App 代理：WebView 要支持设代理（[WebViewFeature.PROXY_OVERRIDE]），不支持时网页照系统网络连 */
    val reachesPages: Boolean = WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)

    private val relay = ProxyRelay { server }
    private val wanted = MutableStateFlow<ProxyServer?>(null)

    /** 正在用的代理，不用时为 null；由 [Connections] 换 */
    @Volatile var server: ProxyServer? = null
        private set

    init {
        scope.launch {
            wanted.collectLatest { next -> if (next == null) stopPages() else startPages() }
        }
    }

    /** 开始用 next 这个代理，为 null 时不用 */
    fun use(next: ProxyServer?) {
        server = next
        wanted.value = next
    }

    /** 给 OkHttp 选代理：用着 App 代理时接到本机转发，不用时照系统的代理设置 */
    val selector: ProxySelector = object : ProxySelector() {
        override fun select(uri: URI): List<Proxy> =
            if (server != null) listOf(Proxy(Proxy.Type.HTTP, relay.start())) else ProxySelector.getDefault()?.select(uri) ?: listOf(Proxy.NO_PROXY)

        override fun connectFailed(uri: URI, address: SocketAddress, failure: IOException) = Unit
    }

    /** 给 OkHttp 连本机转发时带上口令：先带上，不等转发回 407；连的不是转发、或者带了还被拒时不再带 */
    val authenticator = Authenticator { route, response ->
        val toRelay = route?.proxy?.address() == relay.address
        if (!toRelay || response.request.header(PROXY_AUTHORIZATION) != null) null
        else response.request.newBuilder().header(PROXY_AUTHORIZATION, relay.credential).build()
    }

    /** 网页连本机转发时被要口令：是转发在要就替网页回答，返回 true；不是时返回 false，交给网页照常处理 */
    fun answer(handler: HttpAuthHandler, realm: String): Boolean {
        if (realm != RELAY_REALM) return false
        handler.proceed(relay.user, relay.password)
        return true
    }

    /** 开转发，网页的代理设成它 */
    private suspend fun startPages() {
        val address = withContext(Dispatchers.IO) { relay.start() }
        if (!reachesPages) return
        val config = ProxyConfig.Builder().addProxyRule("http://${hostPort(address.address.hostAddress.orEmpty(), address.port)}").build()
        suspendCancellableCoroutine { done -> ProxyController.getInstance().setProxyOverride(config, Runnable::run) { done.resume(Unit) } }
    }

    /** 网页的代理设置清掉，转发不再收新的连接 */
    private suspend fun stopPages() {
        if (reachesPages) {
            suspendCancellableCoroutine { done -> ProxyController.getInstance().clearProxyOverride(Runnable::run) { done.resume(Unit) } }
        }
        withContext(Dispatchers.IO) { relay.stop() }
    }
}
