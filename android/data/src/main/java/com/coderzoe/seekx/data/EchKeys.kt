package com.coderzoe.seekx.data

import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.util.Base64

/** Cloudflare 所有网站共用的 ECH 公钥挂在这个域名的 HTTPS 记录里 */
private const val ECH_HOST = "cloudflare-ech.com"

/** 查 ECH 公钥用的加密 DNS，按这个顺序问，前一个查不到再问下一个；都是国内的，只查这一条记录 */
enum class DohServer(internal val url: String) {
    AliDns("https://dns.alidns.com/dns-query"),
    DnsPod("https://doh.pub/dns-query"),
}

/** 查到的 ECH 公钥（ECHConfigList），和是哪家加密 DNS 给的 */
internal class EchKeySet(val keys: ByteArray, val server: DohServer)

/** 几个加密 DNS 都没查到 ECH 公钥 */
internal class EchKeysUnavailable(cause: Throwable?) : IOException("ECH keys unavailable", cause)

/**
 * Cloudflare 共用的 ECH 公钥：向国内的加密 DNS 查 cloudflare-ech.com 的 HTTPS 记录，按记录的有效期留着；
 * Cloudflare 换了公钥、握手被拒时调 [refresh] 重新查。会在网络上等，不能在主线程调用；now 是 [android.os.SystemClock.elapsedRealtime]
 */
internal class EchKeys(private val http: OkHttpClient, private val now: () -> Long) {
    private var keys: ByteArray? = null
    private var expiresAt = 0L

    /** 还在有效期里的公钥，过期了或者还没有时去查 */
    @Synchronized
    fun current(): ByteArray = keys?.takeIf { now() < expiresAt } ?: refresh().keys

    /** 重新查一次；都查不到时抛出 [EchKeysUnavailable] */
    @Synchronized
    fun refresh(): EchKeySet {
        var failure: IOException? = null
        for (server in DohServer.entries) {
            val record = try {
                ask(server)
            } catch (e: IOException) {
                failure = e
                null
            } ?: continue
            keys = record.keys
            expiresAt = now() + maxOf(record.ttlSeconds, ECH_KEYS_MIN_TTL_S) * 1000
            return EchKeySet(record.keys, server)
        }
        throw EchKeysUnavailable(failure)
    }

    private fun ask(server: DohServer): EchRecord? {
        val query = Base64.getUrlEncoder().withoutPadding().encodeToString(DnsMessages.httpsQuery(ECH_HOST))
        val request = Request.Builder().url("${server.url}?dns=$query").header("Accept", DnsMessages.TYPE).build()
        return http.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw IOException("DoH ${response.code}")
            DnsMessages.echRecord(response.body.bytes())
        }
    }
}
