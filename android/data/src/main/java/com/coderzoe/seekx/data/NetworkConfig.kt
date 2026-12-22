package com.coderzoe.seekx.data

import android.content.Context
import com.coderzoe.seekx.core.NodeSeek
import java.net.InetAddress
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** app 怎么连站点 */
enum class ConnectionMode {
    /** 免代理直连：手机开着代理/VPN 时暂停，照系统网络 */
    Direct,

    /** App 代理：只给这个 app 用的代理 */
    Proxy,

    /** 照系统网络 */
    System,
}

/** 要直连的站点（被拦，都挂在 Cloudflare 上），网络配置页上一个个测；hosts 是用到的域名 */
enum class CheckedSite(val hosts: List<String>) {
    Site(listOf(NodeSeek.HOST)),
    Images(listOf(NodeSeek.IMAGE_API_HOST, NodeSeek.IMAGE_CDN_HOST)),
}

/** 一个站点测出来的样子 */
sealed interface SiteStatus {
    data object Untested : SiteStatus

    data object Checking : SiteStatus

    /** 每个域名测出来的每一步 */
    class Checked internal constructor(val hosts: List<HostCheck>) : SiteStatus {
        /** 第一个没通的域名卡在的那一步，都通时为 null */
        val failure: StepResult.Failed? get() = hosts.firstNotNullOfOrNull { it.failure }

        /** 最慢的那个域名用了多久 */
        val ms: Long get() = hosts.maxOf { it.ms }
    }
}

/**
 * 网络配置：选的连法（免代理直连、App 代理、系统网络）、手机是不是开着代理/VPN、存着的 App 代理、直连用的节点（[nodes]），
 * 由这些算出 app 现在走的路，交给 [Connections]；另外测几个站点连不连得上
 */
class NetworkConfig internal constructor(context: Context, private val probe: SiteProbe, private val connections: Connections, private val scope: CoroutineScope) {
    private val saved = NetworkSettings(context)
    private val watch = NetworkWatch(context)
    private val proxySettings = ProxySettings(context)
    private val modeState = MutableStateFlow(saved.mode)
    private val siteState = MutableStateFlow(CheckedSite.entries.associateWith<CheckedSite, SiteStatus> { SiteStatus.Untested })

    /** 这台手机能直连：加载得了 ECH 用的加密库 */
    private val supported: Boolean = connections.direct.tls.available

    /** 直连用的 Cloudflare 节点 */
    val nodes = CloudflareNodes(saved, probe, scope)

    /** 选的连法，默认免代理直连 */
    val mode: StateFlow<ConnectionMode> = modeState

    /** 手机的流量走着代理/VPN：选了直连时这时暂停，照系统网络连 */
    val proxied: StateFlow<Boolean> = watch.proxied

    /** 存着的 App 代理，还没设过为 null */
    val proxyServer: StateFlow<ProxyServer?> = proxySettings.server

    val sites: StateFlow<Map<CheckedSite, SiteStatus>> = siteState

    /** 现在走的路：选了直连但手机开着代理/VPN、或者这台手机用不了直连时照系统网络 */
    private val route: StateFlow<Route> = combine(modeState, watch.proxied, nodes.inUse, proxySettings.server, ::routeFor)
        .stateIn(scope, SharingStarted.Eagerly, routeFor(modeState.value, watch.proxied.value, nodes.inUse.value, proxySettings.server.value))

    /** app 现在实际怎么连 */
    val inEffect: StateFlow<ConnectionMode> = route.map { it.mode }.stateIn(scope, SharingStarted.Eagerly, route.value.mode)

    init {
        connections.direct.onTrouble = nodes::onTrouble
        connections.switchTo(route.value)
        scope.launch { route.collect { connections.switchTo(it) } }
        scope.launch {
            combine(watch.network, route) { network, route -> network to (route is Route.Direct) }
                .distinctUntilChanged()
                .collect { (_, direct) -> if (direct) nodes.measureIfAuto() }
        }
    }

    /** 选连法；还没存过 App 代理时选不了它，要先在代理服务器页存一个 */
    fun choose(mode: ConnectionMode) {
        if (mode == ConnectionMode.Proxy && proxySettings.server.value == null) return
        saved.mode = mode
        modeState.value = mode
    }

    /** 存下代理服务器页填的，改用 App 代理；填得不对时不存，返回给用户看的原因 */
    fun saveProxy(kind: ProxyKind, host: String, port: String, username: String, password: String): String? =
        when (val input = readProxyInput(kind, host, port, username, password)) {
            is ProxyInput.Invalid -> input.reason
            is ProxyInput.Valid -> {
                proxySettings.save(input.server)
                choose(ConnectionMode.Proxy)
                null
            }
        }

    /** 同时测每个站点的每个域名，测完一个更新一个；正在测时不再开始 */
    fun checkSites() {
        if (siteState.value.values.any { it == SiteStatus.Checking }) return
        siteState.value = CheckedSite.entries.associateWith { SiteStatus.Checking }
        val route = when (val current = connections.route) {
            is Route.Direct -> ProbeRoute.Direct(current.node)
            is Route.Proxy -> ProbeRoute.Proxy(current.server)
            Route.System -> ProbeRoute.System(judgeDns = !proxied.value)
        }
        scope.launch {
            CheckedSite.entries.forEach { site ->
                launch {
                    val hosts = site.hosts.map { host -> async { probe.check(host, route) } }.awaitAll()
                    siteState.update { it + (site to SiteStatus.Checked(hosts)) }
                }
            }
        }
    }

    private fun routeFor(mode: ConnectionMode, proxied: Boolean, node: String, server: ProxyServer?): Route = when (mode) {
        ConnectionMode.Direct -> if (proxied || !supported) Route.System else Route.Direct(InetAddress.getByName(node))
        ConnectionMode.Proxy -> server?.let(Route::Proxy) ?: Route.System
        ConnectionMode.System -> Route.System
    }
}

/** 走这条路算哪种连法 */
private val Route.mode: ConnectionMode
    get() = when (this) {
        is Route.Direct -> ConnectionMode.Direct
        is Route.Proxy -> ConnectionMode.Proxy
        Route.System -> ConnectionMode.System
    }
