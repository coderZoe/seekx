package com.coderzoe.seekx.data

import java.io.EOFException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.util.Base64

/** App 代理的类型 */
enum class ProxyKind { Http, Socks5 }

/** App 代理的服务器：类型、地址、端口，代理要求时带用户名和密码（没有用户名就不带）。toString 不带密码，免得写进日志 */
data class ProxyServer(val kind: ProxyKind, val host: String, val port: Int, val username: String?, val password: String?) {
    /** 地址加端口，IPv6 地址加方括号 */
    val address: String get() = hostPort(host, port)

    override fun toString(): String = "$kind $address"
}

/** 代理说用户名或密码不对，或者它要用户名密码而这边没填 */
internal class ProxyAuthFailed : IOException("proxy authentication failed")

/** 代理连上了，但不肯接到要去的地方；status 是它的回复 */
internal class ProxyRefused(status: String) : IOException("proxy refused: $status")

private const val HTTP_OK = 200
private const val HTTP_OK_END = 299
private const val HTTP_PROXY_AUTH = 407

private const val SOCKS_VERSION = 5
private const val NO_AUTH = 0
private const val PASSWORD_AUTH = 2
private const val SOCKS_CONNECT = 1
private const val ATYP_IPV4 = 1
private const val ATYP_DOMAIN = 3
private const val ATYP_IPV6 = 4
private const val IPV4_BYTES = 4
private const val IPV6_BYTES = 16
private const val PORT_BYTES = 2
private const val BITS_PER_BYTE = 8

/** host:port，IPv6 地址加方括号 */
internal fun hostPort(host: String, port: Int): String = if (':' in host) "[$host]:$port" else "$host:$port"

/** 连上代理服务器，最多等 timeoutMs */
internal fun ProxyServer.connect(timeoutMs: Int): Socket {
    val socket = Socket()
    try {
        socket.connect(InetSocketAddress(host, port), timeoutMs)
    } catch (e: IOException) {
        socket.close()
        throw e
    }
    return socket
}

/**
 * 在连好代理的 socket 上请它接到 host:port，域名交给代理去查：HTTP 代理发 CONNECT，SOCKS5 照协议协商。
 * 用户名密码不对抛出 [ProxyAuthFailed]，不肯接抛出 [ProxyRefused]；最多等多久由 socket 的读超时定
 */
internal fun ProxyServer.tunnel(socket: Socket, host: String, port: Int) = when (kind) {
    ProxyKind.Http -> httpConnect(socket, host, port, username, password)
    ProxyKind.Socks5 -> socksConnect(socket, host, port)
}

/** 请 HTTP 代理接到 host:port：回 2xx 算接上了，407 是用户名密码不对，别的是不肯接 */
internal fun httpConnect(socket: Socket, host: String, port: Int, username: String?, password: String?) {
    val target = hostPort(host, port)
    val authorization = username?.let { "Proxy-Authorization: ${basicCredential(it, password.orEmpty())}\r\n" }.orEmpty()
    socket.getOutputStream().apply {
        write("CONNECT $target HTTP/1.1\r\nHost: $target\r\n$authorization\r\n".toByteArray())
        flush()
    }
    val input = socket.getInputStream()
    val status = input.readAsciiLine()
    if (status.isEmpty()) throw EOFException("代理关了连接")
    while (input.readAsciiLine().isNotEmpty()) Unit
    when (status.split(' ').getOrNull(1)?.toIntOrNull()) {
        in HTTP_OK..HTTP_OK_END -> Unit
        HTTP_PROXY_AUTH -> throw ProxyAuthFailed()
        else -> throw ProxyRefused(status)
    }
}

/** HTTP 的 Basic 认证头的值 */
internal fun basicCredential(user: String, password: String): String = "Basic " + Base64.getEncoder().encodeToString("$user:$password".toByteArray())

/** 照 SOCKS5（RFC 1928）请代理接到 host:port，有用户名时提出用用户名密码认证（RFC 1929） */
private fun ProxyServer.socksConnect(socket: Socket, host: String, port: Int) {
    val output = socket.getOutputStream()
    val input = socket.getInputStream()
    val user = username
    output.send(if (user == null) bytesOf(SOCKS_VERSION, 1, NO_AUTH) else bytesOf(SOCKS_VERSION, 2, NO_AUTH, PASSWORD_AUTH))
    if (input.readByte() != SOCKS_VERSION) throw IOException("不是 SOCKS5 代理")
    when (input.readByte()) {
        NO_AUTH -> Unit
        PASSWORD_AUTH -> if (user == null) throw ProxyAuthFailed() else socksPassword(output, input, user, password.orEmpty())
        else -> throw ProxyAuthFailed()
    }
    output.send(bytesOf(SOCKS_VERSION, SOCKS_CONNECT, 0) + socksAddress(host) + bytesOf(port shr BITS_PER_BYTE, port))
    if (input.readByte() != SOCKS_VERSION) throw IOException("不是 SOCKS5 代理")
    val reply = input.readByte()
    input.readByte()
    val bound = when (input.readByte()) {
        ATYP_IPV4 -> IPV4_BYTES
        ATYP_IPV6 -> IPV6_BYTES
        ATYP_DOMAIN -> input.readByte()
        else -> throw IOException("SOCKS5 回复读不懂")
    }
    input.skipExactly(bound + PORT_BYTES)
    if (reply != 0) throw ProxyRefused("SOCKS5 $reply")
}

private fun socksPassword(output: OutputStream, input: InputStream, user: String, password: String) {
    val name = user.toByteArray()
    val secret = password.toByteArray()
    output.send(bytesOf(1, name.size) + name + bytesOf(secret.size) + secret)
    input.readByte()
    if (input.readByte() != 0) throw ProxyAuthFailed()
}

/** 要去的地址：IP 地址照它的类型发，域名原样发给代理去查 */
private fun socksAddress(host: String): ByteArray {
    val literal = host.all { it.isDigit() || it == '.' } || ':' in host
    if (literal) {
        val bytes = InetAddress.getByName(host).address
        return bytesOf(if (bytes.size == IPV4_BYTES) ATYP_IPV4 else ATYP_IPV6) + bytes
    }
    val name = host.toByteArray(Charsets.US_ASCII)
    return bytesOf(ATYP_DOMAIN, name.size) + name
}

/** 几个 0 到 255 的数拼成的字节 */
private fun bytesOf(vararg values: Int): ByteArray = ByteArray(values.size) { values[it].toByte() }

private fun OutputStream.send(bytes: ByteArray) {
    write(bytes)
    flush()
}

/** 读一个字节，读到头时抛出 EOFException */
private fun InputStream.readByte(): Int = read().also { if (it < 0) throw EOFException("代理关了连接") }

private fun InputStream.skipExactly(count: Int) {
    repeat(count) { readByte() }
}

/** 读一行（到换行为止，不含回车换行），读到头时返回已读的 */
internal fun InputStream.readAsciiLine(): String {
    val line = StringBuilder()
    while (true) {
        val byte = read()
        if (byte < 0 || byte == '\n'.code) return line.trimEnd('\r').toString()
        line.append(byte.toChar())
    }
}
