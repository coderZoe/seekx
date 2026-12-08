package com.coderzoe.seekx.data

import android.system.ErrnoException
import android.system.OsConstants
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.EOFException
import java.io.IOException
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ProxySelector
import java.net.Socket
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.URI
import java.net.UnknownHostException
import java.security.cert.CertificateException
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLPeerUnverifiedException
import javax.net.ssl.SSLSocket

private const val HTTPS_PORT = 443

/** Java 报连接被对方重置时的原话，安卓上常常不带系统的错误号 */
private const val CONNECTION_RESET = "Connection reset"

/** 连一个域名的几步：直连时先取 ECH 公钥、不问 DNS；走 App 代理时先连代理、请它接到站点；照系统网络时先问 DNS */
enum class CheckStep { Keys, Dns, ProxyConnect, ProxyTunnel, Tcp, Tls, Http }

/** 一步没通的原因 */
sealed interface CheckFailure {
    /** 系统 DNS 给的不是 Cloudflare 的地址，被污染了；还是照它连下去 */
    data class Polluted(val address: String) : CheckFailure

    data object NotResolved : CheckFailure

    /** 等了 seconds 秒没有回应 */
    data class Timeout(val seconds: Int) : CheckFailure

    data object Reset : CheckFailure

    data object Refused : CheckFailure

    data object Unreachable : CheckFailure

    /** 对方没说原因就关了连接 */
    data object Closed : CheckFailure

    /** 证书和域名对不上 */
    data object Certificate : CheckFailure

    /** 代理不肯替 app 接到站点 */
    data object ProxyRefused : CheckFailure

    /** 代理说用户名或密码不对，或者它要用户名密码而没填 */
    data object ProxyAuth : CheckFailure

    /** 几个加密 DNS 都没查到 ECH 公钥 */
    data object NoKeys : CheckFailure

    /** ECH 公钥过期，握手被 Cloudflare 拒了 */
    data object KeysRejected : CheckFailure

    data object Other : CheckFailure
}

/** 一步的结果 */
sealed interface StepResult {
    val step: CheckStep

    /** ECH 公钥：server 给的 */
    data class KeysFetched(val server: DohServer, val ms: Long) : StepResult {
        override val step get() = CheckStep.Keys
    }

    /** DNS：系统给的地址 */
    data class Resolved(val address: String) : StepResult {
        override val step get() = CheckStep.Dns
    }

    /** 连上了：step 是连站点（TCP 连接）还是连代理 */
    data class Connected(override val step: CheckStep, val ms: Long) : StepResult

    /** 代理接到了站点，kind 是代理的类型 */
    data class Tunneled(val kind: ProxyKind, val ms: Long) : StepResult {
        override val step get() = CheckStep.ProxyTunnel
    }

    /** encrypted 是握手时用 ECH 把域名加密了 */
    data class Handshaken(val ms: Long, val encrypted: Boolean) : StepResult {
        override val step get() = CheckStep.Tls
    }

    data class Answered(val ms: Long, val status: Int) : StepResult {
        override val step get() = CheckStep.Http
    }

    data class Failed(override val step: CheckStep, val failure: CheckFailure) : StepResult
}

/** 一个域名测出来的每一步，没走到的步不在里面；via 是直连时连的 Cloudflare 节点、走 App 代理时连的代理，照系统网络时为 null */
class HostCheck internal constructor(val host: String, val via: String?, val steps: List<StepResult>) {
    /** 第一步没通的，都通时为 null */
    val failure: StepResult.Failed? get() = steps.firstNotNullOfOrNull { it as? StepResult.Failed }

    /** 连接、转接、握手、请求一共用了多久 */
    val ms: Long
        get() = steps.sumOf {
            when (it) {
                is StepResult.Connected -> it.ms
                is StepResult.Tunneled -> it.ms
                is StepResult.Handshaken -> it.ms
                is StepResult.Answered -> it.ms
                else -> 0L
            }
        }
}

/** 测连接时怎么连（测的都是挂在 Cloudflare 上的站点） */
internal sealed interface ProbeRoute {
    /** 照系统网络连；judgeDns 时检查系统 DNS 有没有被污染（走代理/VPN 时它给的是代理的假地址，不检查） */
    class System(val judgeDns: Boolean) : ProbeRoute

    /** 直连：连 Cloudflare 的节点 node，握手用 ECH 把域名加密 */
    class Direct(val node: InetAddress) : ProbeRoute

    /** 经 App 代理 server 连，域名交给代理去查 */
    class Proxy(val server: ProxyServer) : ProbeRoute
}

/**
 * 一步步测连一个站点的域名，每步记结果和用时，哪步没通就停（DNS 被污染时照样往下连，看连到的是什么）：
 * 直连时取 ECH 公钥、连 Cloudflare 节点；走 App 代理时连代理、请它接到站点；照系统网络时问系统 DNS、连它给的地址（系统设了 HTTP 代理时经它连）。
 * 之后都是握手、请求首页。证书照系统的根证书校验，域名对不上算没通；请求站点首页先领名额，带着 app 平时的浏览器标识和 Cookie
 */
internal class SiteProbe(
    private val pacer: RequestPacer,
    private val direct: DirectConnection,
    private val userAgent: () -> String,
    private val cookies: (host: String) -> String?,
) {
    suspend fun check(host: String, route: ProbeRoute): HostCheck = withContext(Dispatchers.IO) {
        val steps = mutableListOf<StepResult>()
        walk(host, route, steps)
        val via = when (route) {
            is ProbeRoute.Direct -> route.node.hostAddress
            is ProbeRoute.Proxy -> route.server.address
            is ProbeRoute.System -> null
        }
        HostCheck(host, via, steps)
    }

    /** 一步步往下测，每步的结果加进 steps，没通就停 */
    private suspend fun walk(host: String, route: ProbeRoute, steps: MutableList<StepResult>) {
        val socket = when (route) {
            is ProbeRoute.Direct -> reachNode(route.node, steps)
            is ProbeRoute.Proxy -> reachThroughProxy(route.server, host, steps)
            is ProbeRoute.System -> reachBySystem(host, route.judgeDns, steps)
        } ?: return
        socket.use { raw ->
            raw.soTimeout = CHECK_STEP_TIMEOUT_MS
            val encrypted = route is ProbeRoute.Direct
            var tls: SSLSocket? = null
            steps += attempt(CheckStep.Tls, CHECK_STEP_TIMEOUT_MS, { tls = handshake(raw, host, encrypted) }) { ms, _ -> StepResult.Handshaken(ms, encrypted) }
            val secured = tls ?: return
            if (host == NodeSeek.HOST) pacer.acquire(SiteWork.current(), page = true)
            steps += attempt(CheckStep.Http, CHECK_STEP_TIMEOUT_MS, { requestHome(secured, host) }) { ms, status -> StepResult.Answered(ms, status) }
        }
    }

    /** 直连：取 ECH 公钥，连上节点；没通时为 null */
    private fun reachNode(node: InetAddress, steps: MutableList<StepResult>): Socket? {
        steps += attempt(CheckStep.Keys, CHECK_STEP_TIMEOUT_MS, { direct.keys.refresh() }) { ms, set -> StepResult.KeysFetched(set.server, ms) }
        if (steps.last() is StepResult.Failed) return null
        return connected(CheckStep.Tcp, steps) { it.connect(InetSocketAddress(node, HTTPS_PORT), CHECK_STEP_TIMEOUT_MS) }
    }

    /** 走 App 代理：连上代理，请它接到 host；没通时为 null */
    private fun reachThroughProxy(server: ProxyServer, host: String, steps: MutableList<StepResult>): Socket? {
        val socket = connected(CheckStep.ProxyConnect, steps) { it.connect(InetSocketAddress(server.host, server.port), CHECK_STEP_TIMEOUT_MS) } ?: return null
        socket.soTimeout = CHECK_STEP_TIMEOUT_MS
        steps += attempt(CheckStep.ProxyTunnel, CHECK_STEP_TIMEOUT_MS, { server.tunnel(socket, host, HTTPS_PORT) }) { ms, _ -> StepResult.Tunneled(server.kind, ms) }
        if (steps.last() !is StepResult.Failed) return socket
        socket.close()
        return null
    }

    /** 照系统网络：问系统 DNS，连它给的地址的 443 端口，系统设了 HTTP 代理时连代理、让它接到 host；没通时为 null */
    private fun reachBySystem(host: String, judgeDns: Boolean, steps: MutableList<StepResult>): Socket? {
        val address = resolve(host, judgeDns, steps) ?: return null
        val proxy = ProxySelector.getDefault().select(URI("https://$host/")).firstOrNull { it.type() == Proxy.Type.HTTP }
        return connected(CheckStep.Tcp, steps) { socket ->
            if (proxy == null) {
                socket.connect(InetSocketAddress(address, HTTPS_PORT), CHECK_STEP_TIMEOUT_MS)
            } else {
                val proxyAddress = proxy.address() as InetSocketAddress
                socket.connect(InetSocketAddress(proxyAddress.hostString, proxyAddress.port), CHECK_STEP_TIMEOUT_MS)
                socket.soTimeout = CHECK_STEP_TIMEOUT_MS
                httpConnect(socket, host, HTTPS_PORT, username = null, password = null)
            }
        }
    }

    /** 新开一个 socket 照 connect 连上，记一步 step（连站点或连代理）；没连上时关掉，为 null */
    private inline fun connected(step: CheckStep, steps: MutableList<StepResult>, connect: (Socket) -> Unit): Socket? {
        val socket = Socket()
        steps += attempt(step, CHECK_STEP_TIMEOUT_MS, { connect(socket) }) { ms, _ -> StepResult.Connected(step, ms) }
        if (steps.last() !is StepResult.Failed) return socket
        socket.close()
        return null
    }

    /** 连上 address 的 443 端口要多少毫秒，timeout 内连不上时为 null；只连接不握手 */
    fun connectMs(address: InetAddress, timeout: Int): Long? {
        val start = System.nanoTime()
        return try {
            Socket().use { it.connect(InetSocketAddress(address, HTTPS_PORT), timeout) }
            (System.nanoTime() - start) / NANOS_PER_MS
        } catch (_: IOException) {
            null
        }
    }

    /**
     * 测一个 Cloudflare 节点直连时用不用得了：取公钥，连 address，用 host 加密握手；能用时是握完手的结果（ms 是连接加握手），不能用时是卡住的那一步。
     * 公钥过期被拒时重新查一次再测；每步最多等 timeout
     */
    suspend fun reach(address: InetAddress, host: String, timeout: Int): StepResult = withContext(Dispatchers.IO) {
        val result = reachOnce(address, host, timeout)
        if ((result as? StepResult.Failed)?.failure != CheckFailure.KeysRejected) return@withContext result
        try {
            direct.keys.refresh()
        } catch (e: IOException) {
            return@withContext StepResult.Failed(CheckStep.Keys, failureOf(e, timeout))
        }
        reachOnce(address, host, timeout)
    }

    private fun reachOnce(address: InetAddress, host: String, timeout: Int): StepResult {
        try {
            direct.keys.current()
        } catch (e: IOException) {
            return StepResult.Failed(CheckStep.Keys, failureOf(e, timeout))
        }
        return Socket().use { raw ->
            val connected = attempt(CheckStep.Tcp, timeout, { raw.connect(InetSocketAddress(address, HTTPS_PORT), timeout) }) { ms, _ -> StepResult.Connected(CheckStep.Tcp, ms) }
            if (connected !is StepResult.Connected) return@use connected
            raw.soTimeout = timeout
            attempt(CheckStep.Tls, timeout, { handshake(raw, host, encrypted = true) }) { ms, _ -> StepResult.Handshaken(connected.ms + ms, encrypted = true) }
        }
    }

    /** 系统 DNS 给的地址；judgeDns 时看它是不是 Cloudflare 的，不是就被污染了，照样连下去 */
    private fun resolve(host: String, judgeDns: Boolean, steps: MutableList<StepResult>): InetAddress? {
        val system = try {
            InetAddress.getAllByName(host).let { all -> all.firstOrNull { it is Inet4Address } ?: all.first() }
        } catch (_: UnknownHostException) {
            null
        }
        if (system == null) {
            steps += StepResult.Failed(CheckStep.Dns, CheckFailure.NotResolved)
            return null
        }
        val address = system.hostAddress.orEmpty()
        steps += if (judgeDns && !CloudflareRanges.contains(system)) StepResult.Failed(CheckStep.Dns, CheckFailure.Polluted(address)) else StepResult.Resolved(address)
        return system
    }

    /** 在连好的 socket 上握手，encrypted 时用 ECH 把域名加密；握完核对证书是不是 host 的 */
    private fun handshake(socket: Socket, host: String, encrypted: Boolean): SSLSocket {
        val tls = direct.tls.wrap(socket, host, HTTPS_PORT, encrypted)
        tls.startHandshake()
        if (!HttpsURLConnection.getDefaultHostnameVerifier().verify(host, tls.session)) throw SSLPeerUnverifiedException("证书不是 $host 的")
        return tls
    }

    /** 请求首页，返回状态码 */
    private fun requestHome(tls: SSLSocket, host: String): Int {
        val cookie = cookies(host)?.let { "Cookie: $it\r\n" }.orEmpty()
        tls.outputStream.apply {
            write("GET / HTTP/1.1\r\nHost: $host\r\nUser-Agent: ${userAgent()}\r\nAccept: */*\r\n${cookie}Connection: close\r\n\r\n".toByteArray())
            flush()
        }
        val status = tls.inputStream.readAsciiLine()
        return status.split(' ').getOrNull(1)?.toIntOrNull() ?: throw IOException("不是 HTTP 回复：$status")
    }
}

private const val NANOS_PER_MS = 1_000_000L
private const val MS_PER_SECOND = 1_000

/** 做一步并计时：通了用 passed 记结果，出错记成这一步没通；timeoutMs 是这一步最多等多久 */
private inline fun <T> attempt(step: CheckStep, timeoutMs: Int, block: () -> T, passed: (ms: Long, value: T) -> StepResult): StepResult {
    val start = System.nanoTime()
    return try {
        val value = block()
        passed((System.nanoTime() - start) / NANOS_PER_MS, value)
    } catch (e: IOException) {
        StepResult.Failed(step, failureOf(e, timeoutMs))
    }
}

/** 出错的原因：按系统给的错误号和异常分，认不出的算其他；timeoutMs 是这一步最多等了多久 */
private fun failureOf(error: Throwable, timeoutMs: Int): CheckFailure {
    val chain = generateSequence(error) { it.cause }
    val errno = chain.filterIsInstance<ErrnoException>().firstOrNull()?.errno
    return when {
        chain.any { it is EchKeysUnavailable } -> CheckFailure.NoKeys
        error.isEchRejected() -> CheckFailure.KeysRejected
        chain.any { it is ProxyAuthFailed } -> CheckFailure.ProxyAuth
        chain.any { it is ProxyRefused } -> CheckFailure.ProxyRefused
        chain.any { it is UnknownHostException } -> CheckFailure.NotResolved
        chain.any { it is SocketTimeoutException } -> CheckFailure.Timeout(timeoutMs / MS_PER_SECOND)
        errno == OsConstants.ECONNRESET || chain.any { it is SocketException && it.message == CONNECTION_RESET } -> CheckFailure.Reset
        errno == OsConstants.ECONNREFUSED -> CheckFailure.Refused
        errno == OsConstants.ENETUNREACH || errno == OsConstants.EHOSTUNREACH -> CheckFailure.Unreachable
        chain.any { it is SSLPeerUnverifiedException || it is CertificateException } -> CheckFailure.Certificate
        chain.any { it is EOFException } -> CheckFailure.Closed
        else -> CheckFailure.Other
    }
}
