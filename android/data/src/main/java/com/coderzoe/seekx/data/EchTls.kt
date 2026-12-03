package com.coderzoe.seekx.data

import androidx.annotation.Keep
import org.conscrypt.Conscrypt
import org.conscrypt.DomainEncryptionMode
import org.conscrypt.NetworkSecurityPolicy
import org.conscrypt.metrics.CertificateTransparencyVerificationReason
import java.net.InetAddress
import java.net.Socket
import java.security.KeyStore
import java.security.cert.X509Certificate
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLEngine
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory
import javax.net.ssl.TrustManagerFactory
import javax.net.ssl.X509ExtendedTrustManager
import javax.net.ssl.X509TrustManager

/**
 * 直连用的 TLS：加密的连接用打包的 Conscrypt 握手，带上 keys 给的 ECH 公钥，域名加密后才发出去；不加密的照系统的 TLS。
 * 证书都照系统的根证书校验，主机名由用的地方核对（OkHttp 照常核对）。手机上加载不了 Conscrypt 时 [available] 为 false，这时不能直连
 */
internal class EchTls(private val keys: () -> ByteArray) {
    val trustManager: X509TrustManager = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).run {
        init(null as KeyStore?)
        trustManagers.filterIsInstance<X509TrustManager>().first()
    }

    val available: Boolean = Conscrypt.isAvailable()

    private val system: SSLSocketFactory = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trustManager), null) }.socketFactory

    private val encrypted: SSLSocketFactory by lazy {
        SSLContext.getInstance("TLS", Conscrypt.newProvider()).apply { init(null, arrayOf(EchPolicyTrustManager(trustManager)), null) }
            .socketFactory.also { Conscrypt.setUseEngineSocket(it, true) }
    }

    /** 在连好的 socket 上开 TLS 连 host：encrypted 时用 Conscrypt 带上 ECH 公钥，不然照系统的；关掉它连 socket 一起关 */
    fun wrap(socket: Socket, host: String, port: Int, encrypted: Boolean): SSLSocket =
        (if (encrypted) this.encrypted.createSocket(socket, host, port, true).withEch() else system.createSocket(socket, host, port, true)) as SSLSocket

    /** 给 OkHttp 用的：encrypt 说要加密的域名照 [wrap] 加密，别的和没有域名的照系统的 */
    fun socketFactory(encrypt: (host: String) -> Boolean): SSLSocketFactory = EchSocketFactory(encrypt)

    private fun Socket.withEch(): Socket = apply { Conscrypt.setEchConfigList(this as SSLSocket, keys()) }

    private inner class EchSocketFactory(private val encrypt: (String) -> Boolean) : SSLSocketFactory() {
        override fun getDefaultCipherSuites(): Array<String> = system.defaultCipherSuites

        override fun getSupportedCipherSuites(): Array<String> = system.supportedCipherSuites

        override fun createSocket(socket: Socket, host: String, port: Int, autoClose: Boolean): Socket =
            if (encrypt(host)) encrypted.createSocket(socket, host, port, autoClose).withEch() else system.createSocket(socket, host, port, autoClose)

        override fun createSocket(host: String, port: Int): Socket =
            if (encrypt(host)) encrypted.createSocket(host, port).withEch() else system.createSocket(host, port)

        override fun createSocket(host: String, port: Int, localHost: InetAddress, localPort: Int): Socket =
            if (encrypt(host)) encrypted.createSocket(host, port, localHost, localPort).withEch() else system.createSocket(host, port, localHost, localPort)

        override fun createSocket(host: InetAddress, port: Int): Socket = system.createSocket(host, port)

        override fun createSocket(address: InetAddress, port: Int, localAddress: InetAddress, localPort: Int): Socket =
            system.createSocket(address, port, localAddress, localPort)
    }
}

/**
 * 系统的证书校验器，另外回答 Conscrypt 域名要不要加密：Conscrypt 的连接只在要加密时才建，所以都答必须加密，没有公钥时宁可连不上也不发出明文的域名。
 * Conscrypt 反射找 getNetworkSecurityPolicy 和带连接的两个校验方法，所以这个类要公开、方法要保留；
 * 只实现 X509TrustManager，X509ExtendedTrustManager 会被 Conscrypt 包上一层，包过的就找不到这些方法了
 */
@Keep
internal class EchPolicyTrustManager(private val system: X509TrustManager) : X509TrustManager {
    private val policy = object : NetworkSecurityPolicy {
        override fun getDomainEncryptionMode(hostname: String?): DomainEncryptionMode = DomainEncryptionMode.REQUIRED

        override fun isCertificateTransparencyVerificationRequired(hostname: String?): Boolean = false

        override fun getCertificateTransparencyVerificationReason(hostname: String?): CertificateTransparencyVerificationReason =
            CertificateTransparencyVerificationReason.UNKNOWN
    }

    fun getNetworkSecurityPolicy(): NetworkSecurityPolicy = policy

    override fun getAcceptedIssuers(): Array<X509Certificate> = system.acceptedIssuers

    override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = system.checkClientTrusted(chain, authType)

    override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) = system.checkServerTrusted(chain, authType)

    fun checkServerTrusted(chain: Array<X509Certificate>, authType: String, socket: Socket) {
        if (system is X509ExtendedTrustManager) system.checkServerTrusted(chain, authType, socket) else system.checkServerTrusted(chain, authType)
    }

    fun checkServerTrusted(chain: Array<X509Certificate>, authType: String, engine: SSLEngine) {
        if (system is X509ExtendedTrustManager) system.checkServerTrusted(chain, authType, engine) else system.checkServerTrusted(chain, authType)
    }
}
