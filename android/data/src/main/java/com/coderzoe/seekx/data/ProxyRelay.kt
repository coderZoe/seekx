package com.coderzoe.seekx.data

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** 转发要的口令里的用户名，密码每次打开 app 随机生成 */
private const val RELAY_USER = "seekx"
private const val PASS_BYTES = 18

/** 网页第一次没带口令时，回 407 里写的认证名，回答口令时靠它认出是转发在要 */
internal const val RELAY_REALM = "seekx-relay"

private const val BACKLOG = 16
private val HEAD_END = "\r\n\r\n".toByteArray()

/**
 * App 代理的本机转发：在 127.0.0.1 的随机端口上收 app 自己（原生请求和网页）发来的 CONNECT，经 upstream 给的代理接到要去的地方，
 * 再在两边之间来回搬数据。要带口令（Basic 认证，见 [credential]），手机上别的 app 借不了；网页第一次没带时回 407，让它带上再来
 */
internal class ProxyRelay(private val upstream: () -> ProxyServer?) {
    private val pass: String = ByteArray(PASS_BYTES).also(SecureRandom()::nextBytes).let(Base64.getUrlEncoder().withoutPadding()::encodeToString)
    private val workers: ExecutorService = Executors.newCachedThreadPool { task -> Thread(task, "proxy-relay").apply { isDaemon = true } }
    private var listening: ServerSocket? = null

    /** 带在请求头里的口令（Proxy-Authorization 的值） */
    val credential: String = basicCredential(RELAY_USER, pass)

    /** 网页回答 407 时填的用户名和密码 */
    val user: String get() = RELAY_USER
    val password: String get() = pass

    /** 转发的地址，没开时为 null */
    val address: InetSocketAddress?
        @Synchronized get() = listening?.localSocketAddress as? InetSocketAddress

    /** 开着就返回地址，没开就开；会占一个本机端口，不在主线程调用 */
    @Synchronized
    fun start(): InetSocketAddress {
        address?.let { return it }
        val server = ServerSocket(0, BACKLOG, InetAddress.getLoopbackAddress())
        listening = server
        workers.execute { accept(server) }
        return server.localSocketAddress as InetSocketAddress
    }

    /** 不再收新的连接；已经接通的照常搬完 */
    @Synchronized
    fun stop() {
        listening?.close()
        listening = null
    }

    private fun accept(server: ServerSocket) {
        while (true) {
            val client = try {
                server.accept()
            } catch (_: IOException) {
                return
            }
            workers.execute { serve(client) }
        }
    }

    /** 一个连进来的：没带对口令回 407、接着读下一个请求；带对了就接通，不是 CONNECT 的不管 */
    private fun serve(client: Socket) {
        client.use { answer(client) }
    }

    private fun answer(client: Socket) {
        client.soTimeout = PROXY_CONNECT_TIMEOUT_MS
        val input = client.getInputStream()
        val output = client.getOutputStream()
        while (true) {
            val head = try {
                input.readHead()
            } catch (_: IOException) {
                null
            } ?: return
            val lines = head.split("\r\n")
            val parts = lines.first().split(' ')
            if (!authorized(lines.drop(1))) {
                output.write("HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic realm=\"$RELAY_REALM\"\r\nContent-Length: 0\r\n\r\n".toByteArray())
                output.flush()
                continue
            }
            val target = parts.getOrNull(1)?.takeIf { parts.first() == "CONNECT" }?.let(::parseTarget)
            if (target == null) {
                output.write("HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".toByteArray())
                output.flush()
                return
            }
            val remote = try {
                open(target.first, target.second)
            } catch (_: IOException) {
                output.write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".toByteArray())
                output.flush()
                return
            }
            remote.use {
                output.write("HTTP/1.1 200 Connection Established\r\n\r\n".toByteArray())
                output.flush()
                client.soTimeout = 0
                splice(client, remote)
            }
            return
        }
    }

    /** 经代理接到 host:port，连接和协商各最多等 [PROXY_CONNECT_TIMEOUT_MS]；没有代理时算连不上 */
    private fun open(host: String, port: Int): Socket {
        val server = upstream() ?: throw IOException("App 代理没开")
        val socket = server.connect(PROXY_CONNECT_TIMEOUT_MS)
        try {
            socket.soTimeout = PROXY_CONNECT_TIMEOUT_MS
            server.tunnel(socket, host, port)
            socket.soTimeout = 0
        } catch (e: IOException) {
            socket.close()
            throw e
        }
        return socket
    }

    private fun authorized(headers: List<String>): Boolean {
        val given = headers.firstOrNull { it.substringBefore(':').trim().equals("Proxy-Authorization", ignoreCase = true) }?.substringAfter(':')?.trim() ?: return false
        return MessageDigest.isEqual(given.toByteArray(), credential.toByteArray())
    }

    /** 两边来回搬，一边读到头就告诉另一边不会再发了，两边都搬完才算完；哪边出错就都关掉 */
    private fun splice(client: Socket, remote: Socket) {
        val back = workers.submit { carry(remote, client) }
        carry(client, remote)
        back.get()
    }

    private fun carry(from: Socket, to: Socket) {
        try {
            from.getInputStream().copyTo(to.getOutputStream(), RELAY_BUFFER_BYTES)
            to.shutdownOutput()
        } catch (_: IOException) {
            from.close()
            to.close()
        }
    }
}

/** 读到请求头结束（空行）为止，不含空行；一个字也没读到对方就关了时为 null，太长时抛出 IOException */
private fun InputStream.readHead(): String? {
    val head = ByteArrayOutputStream()
    var matched = 0
    while (matched < HEAD_END.size) {
        val byte = read()
        if (byte < 0) {
            if (head.size() == 0) return null
            throw IOException("请求头没读完对方就关了")
        }
        head.write(byte)
        if (head.size() > RELAY_HEAD_MAX_BYTES) throw IOException("请求头太长")
        matched = if (byte.toByte() == HEAD_END[matched]) matched + 1 else if (byte.toByte() == HEAD_END[0]) 1 else 0
    }
    return head.toString(Charsets.ISO_8859_1.name()).removeSuffix("\r\n\r\n")
}

/** CONNECT 的目标 host:port（IPv6 带方括号），读不懂时为 null */
private fun parseTarget(target: String): Pair<String, Int>? {
    val port = target.substringAfterLast(':').toIntOrNull() ?: return null
    val host = target.substringBeforeLast(':').removeSurrounding("[", "]")
    return if (host.isEmpty()) null else host to port
}
