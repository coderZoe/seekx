package com.coderzoe.seekx.data

import android.content.Context
import android.os.SystemClock
import com.coderzoe.seekx.core.NodeSeek
import java.net.InetAddress
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex

private const val PREFERENCES = "network"
private const val MODE_KEY = "mode"
private const val NODES_KEY = "cloudflare_nodes"
private const val FIXED_KEY = "cloudflare_fixed"
private const val BEST_KEY = "cloudflare_best"
private const val NODE_SEPARATOR = ","

/** 节点列表一开始的几个：NodeSeek 自己在 Cloudflare 上的地址（2026-12-02 在国外查到）。Cloudflare 的节点哪个站点都能连 */
private val DEFAULT_NODES = listOf("104.26.10.72", "104.26.11.72", "172.67.70.75")

private val IPV4 = Regex("^(\\d{1,3})\\.(\\d{1,3})\\.(\\d{1,3})\\.(\\d{1,3})$")
private const val OCTET_MAX = 255

/** text 是 IPv4 地址时返回它的规整写法，不是时为 null */
internal fun ipv4(text: String): String? {
    val octets = IPV4.matchEntire(text.trim())?.groupValues?.drop(1)?.map(String::toInt) ?: return null
    return octets.takeIf { all -> all.all { it <= OCTET_MAX } }?.joinToString(".")
}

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

/** 直连时用哪个 Cloudflare 节点：自动挑测速最快的，或者固定用列表里的一个 */
sealed interface CloudflareChoice {
    data object Auto : CloudflareChoice

    data class Fixed(val address: String) : CloudflareChoice
}

/** 节点列表里的一个：measuring 时正在测；result 是上次测的，握完了手（能用）或者卡住的那一步，还没测过时为 null */
class CloudflareNode internal constructor(val address: String, val measuring: Boolean, val result: StepResult?) {
    /** 能用时连接加握手用了多久 */
    val ms: Long? get() = (result as? StepResult.Handshaken)?.ms
}

/** 往节点列表里加一个的结果 */
enum class NodeAdding { Added, NotIpv4, Listed }

/** 正在找更快的节点：测到第几个、一共要测几个 */
data class NodeScan internal constructor(val done: Int, val total: Int)

/** 删掉的几个节点，交给 [NetworkConfig.restoreNodes] 能撤销；removed 是删前的位置和地址，fixed、best 是删前固定用的、自动优选挑中的、也被删了的那个 */
class NodeRemoval internal constructor(internal val removed: List<IndexedValue<String>>, internal val fixed: String?, internal val best: String?) {
    val count: Int get() = removed.size
}

/**
 * 网络配置：选的连法（免代理直连、App 代理、系统网络）、手机是不是开着代理/VPN、存着的 App 代理、直连用的 Cloudflare 节点（列表、测速、自动优选或固定一个），
 * 以及测几个站点连不连得上。由这些算出 app 现在走的路，交给 [Connections]；自动优选时，打开 app、换了网络、直连的请求连不上时在后台测速换节点
 */
class NetworkConfig internal constructor(context: Context, private val probe: SiteProbe, private val connections: Connections, private val scope: CoroutineScope) {
    private val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    private val watch = NetworkWatch(context)
    private val proxySettings = ProxySettings(context)
    private val direct = connections.direct
    private val modeState = MutableStateFlow(readMode())
    private val addressesState = MutableStateFlow(readNodes())
    private val choiceState = MutableStateFlow(readChoice())
    private val bestState = MutableStateFlow(preferences.getString(BEST_KEY, null)?.takeIf { it in addressesState.value })
    private val resultsState = MutableStateFlow<Map<String, StepResult>>(emptyMap())
    private val measuringState = MutableStateFlow<Set<String>>(emptySet())
    private val siteState = MutableStateFlow(CheckedSite.entries.associateWith<CheckedSite, SiteStatus> { SiteStatus.Untested })
    private val measuring = Mutex()
    private val scanState = MutableStateFlow<NodeScan?>(null)
    private val scanDispatcher = Dispatchers.IO.limitedParallelism(SCAN_PARALLEL)

    @Volatile private var measuredAt = Long.MIN_VALUE

    /** 这台手机能直连：加载得了 ECH 用的加密库 */
    private val supported: Boolean = direct.tls.available

    /** 选的连法，默认免代理直连 */
    val mode: StateFlow<ConnectionMode> = modeState

    /** 手机的流量走着代理/VPN：选了直连时这时暂停，照系统网络连 */
    val proxied: StateFlow<Boolean> = watch.proxied

    /** 存着的 App 代理，还没设过为 null */
    val proxyServer: StateFlow<ProxyServer?> = proxySettings.server

    /** 直连用哪个节点 */
    val cloudflare: StateFlow<CloudflareChoice> = choiceState

    /** 自动优选用的节点：测得最快的，还没测出来时用列表里的第一个 */
    val autoNode: StateFlow<String> = combine(bestState, addressesState) { best, addresses -> best ?: addresses.first() }
        .stateIn(scope, SharingStarted.Eagerly, bestState.value ?: addressesState.value.first())

    /** 节点列表，按加进来的先后 */
    val nodes: StateFlow<List<CloudflareNode>> = combine(addressesState, measuringState, resultsState) { addresses, measuring, results ->
        addresses.map { CloudflareNode(it, it in measuring, results[it]) }
    }.stateIn(scope, SharingStarted.Eagerly, addressesState.value.map { CloudflareNode(it, measuring = false, result = null) })

    /** 正在给节点测速 */
    val measuringNodes: StateFlow<Boolean> = measuringState.map { it.isNotEmpty() }.stateIn(scope, SharingStarted.Eagerly, false)

    val sites: StateFlow<Map<CheckedSite, SiteStatus>> = siteState

    /** 正在找更快的节点时的进度，没在找时为 null */
    val nodeScan: StateFlow<NodeScan?> = scanState

    /** 现在走的路：选了直连但手机开着代理/VPN、或者这台手机用不了直连时照系统网络 */
    private val route: StateFlow<Route> = combine(modeState, watch.proxied, choiceState, autoNode, proxySettings.server, ::routeFor)
        .stateIn(scope, SharingStarted.Eagerly, routeFor(modeState.value, watch.proxied.value, choiceState.value, autoNode.value, proxySettings.server.value))

    /** app 现在实际怎么连 */
    val inEffect: StateFlow<ConnectionMode> = route.map { it.mode }.stateIn(scope, SharingStarted.Eagerly, route.value.mode)

    init {
        direct.onTrouble = ::onNodeTrouble
        connections.switchTo(route.value)
        scope.launch { route.collect { connections.switchTo(it) } }
        scope.launch {
            combine(watch.network, route) { network, route -> network to (route is Route.Direct) }
                .distinctUntilChanged()
                .collect { (_, direct) -> if (direct && choiceState.value == CloudflareChoice.Auto) measureCloudflare() }
        }
    }

    /** 选连法；还没存过 App 代理时选不了它，要先在代理服务器页存一个 */
    fun choose(mode: ConnectionMode) {
        if (mode == ConnectionMode.Proxy && proxySettings.server.value == null) return
        preferences.edit().putString(MODE_KEY, mode.stored).apply()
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

    fun chooseCloudflare(choice: CloudflareChoice) {
        preferences.edit().apply {
            if (choice is CloudflareChoice.Fixed) putString(FIXED_KEY, choice.address) else remove(FIXED_KEY)
        }.apply()
        choiceState.value = choice
    }

    /** 把 text 加进节点列表、马上测一次；不是 IPv4 地址、已经在列表里时不加 */
    fun addNode(text: String): NodeAdding {
        val address = ipv4(text) ?: return NodeAdding.NotIpv4
        if (address in addressesState.value) return NodeAdding.Listed
        saveNodes(addressesState.value + address)
        scope.launch {
            measure(listOf(address))
            pickBest()
        }
        return NodeAdding.Added
    }

    /**
     * 从节点列表里删掉这几个，至少留一个，一个都留不下时不删、返回 null；固定用的被删时改回自动优选，自动优选挑的被删时重新挑。
     * 返回的交给 [restoreNodes] 能撤销
     */
    fun removeNodes(addresses: Set<String>): NodeRemoval? {
        val current = addressesState.value
        val removed = current.withIndex().filter { it.value in addresses }
        if (removed.isEmpty() || removed.size == current.size) return null
        val fixed = (choiceState.value as? CloudflareChoice.Fixed)?.address?.takeIf { it in addresses }
        val best = bestState.value?.takeIf { it in addresses }
        saveNodes(current - addresses)
        if (fixed != null) chooseCloudflare(CloudflareChoice.Auto)
        if (best != null) {
            preferences.edit().remove(BEST_KEY).apply()
            bestState.value = null
            pickBest()
        }
        return NodeRemoval(removed, fixed, best)
    }

    /** 撤销删除：删掉的放回原来的位置；删前固定用的、自动优选挑中的是其中一个时，改回用它 */
    fun restoreNodes(removal: NodeRemoval) {
        val restored = addressesState.value.toMutableList()
        removal.removed.forEach { (index, address) -> if (address !in restored) restored.add(index.coerceAtMost(restored.size), address) }
        saveNodes(restored)
        removal.fixed?.let { chooseCloudflare(CloudflareChoice.Fixed(it)) }
        removal.best?.let(::keepBest)
    }

    /**
     * 在这台手机的网络上找更快的节点：Cloudflare 公布的地址段每一块挑一个地址（[CloudflareRanges.spread]），先只测连接，
     * 连得最快的 [SCAN_HANDSHAKES] 个再真握手一次，同时把列表里的也重测一遍；握得了手、比列表里最快的还快的，最多 [SCAN_ADDS_MAX] 个按快慢加到列表最后。
     * 只往列表里加，不删不换已有的，找完再挑一次自动优选的；返回加了几个，正在测速或正在找时不找，返回 null
     */
    suspend fun findFasterNodes(): Int? {
        if (!measuring.tryLock()) return null
        try {
            val candidates = CloudflareRanges.spread()
            val total = candidates.size + SCAN_HANDSHAKES
            val done = AtomicInteger()
            val step = { advance(done.incrementAndGet(), total) }
            scanState.value = NodeScan(0, total)
            val reached = coroutineScope {
                candidates.map { address -> async(scanDispatcher) { probe.connectMs(address, SCAN_CONNECT_TIMEOUT_MS)?.let { address to it }.also { step() } } }.awaitAll()
            }.filterNotNull()
            val shortlist = reached.sortedBy { (_, ms) -> ms }.take(SCAN_HANDSHAKES).map { (address, _) -> address }
            done.set(candidates.size + SCAN_HANDSHAKES - shortlist.size)
            val shaken = coroutineScope {
                launch { measure(addressesState.value) }
                shortlist.map { address -> async { (address.hostAddress.orEmpty() to probe.reach(address, NodeSeek.HOST, CLOUDFLARE_TIMEOUT_MS)).also { step() } } }.awaitAll()
            }
            val listed = addressesState.value
            val fastest = listed.mapNotNull { (resultsState.value[it] as? StepResult.Handshaken)?.ms }.minOrNull()
            val faster = shaken
                .mapNotNull { (address, result) -> (result as? StepResult.Handshaken)?.let { address to it } }
                .filter { (address, result) -> address !in listed && (fastest == null || result.ms < fastest) }
                .sortedBy { (_, result) -> result.ms }
                .take(SCAN_ADDS_MAX)
            if (faster.isNotEmpty()) {
                resultsState.update { it + faster }
                saveNodes(addressesState.value + faster.map { (address, _) -> address })
            }
            pickBest()
            return faster.size
        } finally {
            scanState.value = null
            measuring.unlock()
        }
    }

    /** 找更快的节点测完了 done 个：进度只往前走，几个同时测完时先报的小数不会盖住后报的大数 */
    private fun advance(done: Int, total: Int) {
        scanState.update { current -> current?.let { NodeScan(maxOf(it.done, done), total) } }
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

    /** 给列表里的节点测速，正在测时不再开始 */
    fun measureCloudflare() {
        if (!measuring.tryLock()) return
        scope.launch {
            try {
                measure(addressesState.value)
                pickBest()
            } finally {
                measuring.unlock()
            }
        }
    }

    /** 直连的请求连不上：自动优选时在后台重新测速，离上次测速不到 [NODE_REMEASURE_GAP_MS] 时不测 */
    private fun onNodeTrouble() {
        if (choiceState.value != CloudflareChoice.Auto) return
        if (SystemClock.elapsedRealtime() - measuredAt < NODE_REMEASURE_GAP_MS) return
        measureCloudflare()
    }

    /** 同时测这几个节点（正在测的不再测），测完一个出一个；不管怎样结束都去掉"测速中"。不换自动优选的，由调用的地方测完再挑 */
    private suspend fun measure(addresses: List<String>) {
        measuredAt = SystemClock.elapsedRealtime()
        var started = emptyList<String>()
        measuringState.update { measuring ->
            started = addresses.filterNot { it in measuring }
            measuring + started
        }
        coroutineScope {
            started.forEach { address ->
                launch {
                    try {
                        val result = probe.reach(InetAddress.getByName(address), NodeSeek.HOST, CLOUDFLARE_TIMEOUT_MS)
                        resultsState.update { it + (address to result) }
                    } finally {
                        measuringState.update { it - address }
                    }
                }
            }
        }
    }

    /** 列表里测得最快的能用的记成自动优选的；一个都不能用时留着原来的 */
    private fun pickBest() {
        val results = resultsState.value
        val best = addressesState.value
            .mapNotNull { address -> (results[address] as? StepResult.Handshaken)?.let { address to it.ms } }
            .minByOrNull { (_, ms) -> ms }?.first ?: return
        keepBest(best)
    }

    /** 自动优选用 address，记在本机 */
    private fun keepBest(address: String) {
        preferences.edit().putString(BEST_KEY, address).apply()
        bestState.value = address
    }

    private fun saveNodes(addresses: List<String>) {
        preferences.edit().putString(NODES_KEY, addresses.joinToString(NODE_SEPARATOR)).apply()
        addressesState.value = addresses
    }

    private fun readNodes(): List<String> =
        preferences.getString(NODES_KEY, null)?.split(NODE_SEPARATOR)?.filter { it.isNotEmpty() }?.takeIf { it.isNotEmpty() } ?: DEFAULT_NODES

    private fun readChoice(): CloudflareChoice =
        preferences.getString(FIXED_KEY, null)?.takeIf { it in addressesState.value }?.let(CloudflareChoice::Fixed) ?: CloudflareChoice.Auto

    private fun readMode(): ConnectionMode =
        preferences.getString(MODE_KEY, null)?.let { stored -> ConnectionMode.entries.firstOrNull { it.stored == stored } } ?: ConnectionMode.Direct

    private fun routeFor(mode: ConnectionMode, proxied: Boolean, choice: CloudflareChoice, auto: String, server: ProxyServer?): Route = when (mode) {
        ConnectionMode.Direct -> if (proxied || !supported) Route.System else Route.Direct(InetAddress.getByName((choice as? CloudflareChoice.Fixed)?.address ?: auto))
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

/** 连法存在本机的值：写死，不跟着代码里的名字变 */
private val ConnectionMode.stored: String
    get() = when (this) {
        ConnectionMode.Direct -> "Direct"
        ConnectionMode.Proxy -> "Proxy"
        ConnectionMode.System -> "System"
    }
