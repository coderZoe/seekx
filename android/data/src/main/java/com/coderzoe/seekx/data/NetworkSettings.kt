package com.coderzoe.seekx.data

import android.content.Context
import android.content.SharedPreferences

private const val PREFERENCES = "network"
private const val MODE_KEY = "mode"
private const val NODES_KEY = "cloudflare_nodes"
private const val FIXED_KEY = "cloudflare_fixed"
private const val BEST_KEY = "cloudflare_best"
private const val NODE_SEPARATOR = ","

/** 节点列表一开始的几个：NodeSeek 自己在 Cloudflare 上的地址（2026-12-02 在国外查到）。Cloudflare 的节点哪个站点都能连 */
private val DEFAULT_NODES = listOf("104.26.10.72", "104.26.11.72", "172.67.70.75")

/** 存着的网络配置：选的连法、直连用的节点列表、固定用的节点、自动优选挑中的节点 */
internal class NetworkSettings(context: Context) {
    private val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    /** 选的连法，没选过时是免代理直连 */
    var mode: ConnectionMode
        get() = preferences.getString(MODE_KEY, null)?.let { stored -> ConnectionMode.entries.firstOrNull { it.stored == stored } } ?: ConnectionMode.Direct
        set(value) = preferences.edit().putString(MODE_KEY, value.stored).apply()

    /** 节点列表，按加进来的先后；没存过时是一开始的那几个 */
    var nodes: List<String>
        get() = preferences.getString(NODES_KEY, null)?.split(NODE_SEPARATOR)?.filter { it.isNotEmpty() }?.takeIf { it.isNotEmpty() } ?: DEFAULT_NODES
        set(value) = preferences.edit().putString(NODES_KEY, value.joinToString(NODE_SEPARATOR)).apply()

    /** 固定用的节点，自动优选时为 null */
    var fixed: String?
        get() = preferences.getString(FIXED_KEY, null)
        set(value) = preferences.edit().putOrRemove(FIXED_KEY, value).apply()

    /** 自动优选挑中的节点，还没挑过时为 null */
    var best: String?
        get() = preferences.getString(BEST_KEY, null)
        set(value) = preferences.edit().putOrRemove(BEST_KEY, value).apply()
}

private fun SharedPreferences.Editor.putOrRemove(key: String, value: String?) = if (value != null) putString(key, value) else remove(key)

/** 连法存在本机的值：写死，不跟着代码里的名字变 */
private val ConnectionMode.stored: String
    get() = when (this) {
        ConnectionMode.Direct -> "Direct"
        ConnectionMode.Proxy -> "Proxy"
        ConnectionMode.System -> "System"
    }
