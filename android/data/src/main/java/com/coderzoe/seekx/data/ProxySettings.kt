package com.coderzoe.seekx.data

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

private const val PREFERENCES = "app_proxy"
private const val SECRETS = "app-proxy"
private const val KIND_KEY = "kind"
private const val HOST_KEY = "host"
private const val PORT_KEY = "port"
private const val USERNAME_KEY = "username"
private const val PASSWORD_KEY = "password"

private const val PORT_MIN = 1
private const val PORT_MAX = 65535

/** SOCKS5 的用户名、密码最长多少字节（协议里各用一个字节写长度） */
private const val SOCKS_FIELD_MAX = 255

/** 代理服务器页填的内容，检查过的结果 */
internal sealed interface ProxyInput {
    data class Valid(val server: ProxyServer) : ProxyInput

    /** 填得不对，reason 给用户看 */
    data class Invalid(val reason: String) : ProxyInput
}

/** 检查代理服务器页填的：地址去掉首尾空白和 IPv6 的方括号，端口要在 1 到 65535 之间，填了密码要有用户名；用户名为空就是不用认证 */
internal fun readProxyInput(kind: ProxyKind, host: String, port: String, username: String, password: String): ProxyInput {
    val address = host.trim().removeSurrounding("[", "]")
    val number = port.trim().toIntOrNull()
    return when {
        address.isEmpty() -> ProxyInput.Invalid("请填写地址")
        address.any { it.isWhitespace() || it == '/' } -> ProxyInput.Invalid("地址只填域名或 IP，不带 http://")
        port.isBlank() -> ProxyInput.Invalid("请填写端口")
        number == null || number !in PORT_MIN..PORT_MAX -> ProxyInput.Invalid("端口要在 1 到 65535 之间")
        username.isEmpty() && password.isNotEmpty() -> ProxyInput.Invalid("填了密码也要填用户名")
        kind == ProxyKind.Socks5 && (username.toByteArray().size > SOCKS_FIELD_MAX || password.toByteArray().size > SOCKS_FIELD_MAX) ->
            ProxyInput.Invalid("用户名和密码都不能超过 255 个字节")
        else -> ProxyInput.Valid(ProxyServer(kind, address, number, username.ifEmpty { null }, password.takeIf { username.isNotEmpty() }))
    }
}

/** 存着的 App 代理：类型、地址、端口存在本机设置里，用户名和密码用系统密钥库加密存 */
internal class ProxySettings(context: Context) {
    private val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    private val secrets = SecretStore(context, SECRETS)
    private val state = MutableStateFlow(read())

    /** 还没设过为 null */
    val server: StateFlow<ProxyServer?> = state

    fun save(server: ProxyServer) {
        preferences.edit().putString(KIND_KEY, server.kind.stored).putString(HOST_KEY, server.host).putInt(PORT_KEY, server.port).apply()
        if (server.username != null) secrets.put(USERNAME_KEY, server.username) else secrets.remove(USERNAME_KEY)
        if (server.password != null) secrets.put(PASSWORD_KEY, server.password) else secrets.remove(PASSWORD_KEY)
        state.value = server
    }

    private fun read(): ProxyServer? {
        val kind = preferences.getString(KIND_KEY, null)?.let { stored -> ProxyKind.entries.firstOrNull { it.stored == stored } } ?: return null
        val host = preferences.getString(HOST_KEY, null) ?: return null
        val username = secrets.takeIf { it.contains(USERNAME_KEY) }?.get(USERNAME_KEY)
        return ProxyServer(kind, host, preferences.getInt(PORT_KEY, 0), username, secrets.takeIf { username != null }?.get(PASSWORD_KEY))
    }
}

/** 代理类型存在本机的值：写死，不跟着代码里的名字变 */
private val ProxyKind.stored: String
    get() = when (this) {
        ProxyKind.Http -> "Http"
        ProxyKind.Socks5 -> "Socks5"
    }
