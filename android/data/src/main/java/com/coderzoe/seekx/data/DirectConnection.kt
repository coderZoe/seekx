package com.coderzoe.seekx.data

import android.os.SystemClock
import okhttp3.Dns
import okhttp3.Interceptor
import okhttp3.OkHttpClient
import okhttp3.Response
import org.conscrypt.EchRejectedException
import java.io.IOException
import java.net.InetAddress
import javax.net.ssl.SSLSocketFactory

/** 要直连的站点：挂在 Cloudflare 上、在国内被拦的 NodeSeek（帖子里的图片也在它的子域名上）和 NodeImage 图床，连同子域名 */
private val DIRECT_DOMAINS = listOf("nodeseek.com", "nodeimage.com")

/** host 是不是要直连的站点 */
internal fun isDirectHost(host: String): Boolean = DIRECT_DOMAINS.any { host == it || host.endsWith(".$it") }

/** 握手因为 ECH 公钥过期被 Cloudflare 拒了 */
internal fun Throwable.isEchRejected(): Boolean = generateSequence(this) { it.cause }.any { it is EchRejectedException }

/**
 * 免代理直连：[node] 不为 null 时，要直连的站点不问系统 DNS，连这个 Cloudflare 节点，握手用 ECH 把域名加密；为 null 时这几样都照系统的。
 * 节点由 [Connections] 换；直连的请求连不上时调 [onTrouble]
 */
internal class DirectConnection(keysHttp: OkHttpClient) {
    val keys = EchKeys(keysHttp, SystemClock::elapsedRealtime)
    val tls = EchTls(keys::current)

    /** 直连用的 Cloudflare 节点，不直连时为 null */
    @Volatile var node: InetAddress? = null

    /** 正在直连 */
    val active: Boolean get() = node != null

    /** 直连的请求没连上、没握完手时调，自动优选靠它重新测速 */
    @Volatile var onTrouble: () -> Unit = {}

    /** 直连时要直连的站点给节点的地址，别的照系统 DNS */
    val dns: Dns = DirectDns()

    /** 直连时要直连的站点用 ECH 握手，别的照系统的 TLS */
    val socketFactory: SSLSocketFactory = tls.socketFactory { host -> active && isDirectHost(host) }

    /** 公钥过期被拒时重查再发，直连出别的错时告诉 [onTrouble] */
    val watch: Interceptor = Watch()

    private inner class DirectDns : Dns {
        override fun lookup(hostname: String): List<InetAddress> = node?.takeIf { isDirectHost(hostname) }?.let(::listOf) ?: Dns.SYSTEM.lookup(hostname)
    }

    /** 公钥换了、握手被拒时重新查一次公钥再发（被拒的握手没有发出请求）；直连的请求出别的错时告诉 [onTrouble] */
    private inner class Watch : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response {
            val direct = active && isDirectHost(chain.request().url.host)
            return try {
                chain.proceed(chain.request())
            } catch (e: IOException) {
                if (!direct || chain.call().isCanceled()) throw e
                if (!e.isEchRejected()) {
                    onTrouble()
                    throw e
                }
                keys.refresh()
                chain.proceed(chain.request())
            }
        }
    }
}
