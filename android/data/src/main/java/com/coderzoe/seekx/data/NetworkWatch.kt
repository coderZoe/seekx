package com.coderzoe.seekx.data

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * 系统给 app 的网络：现在用的是哪个（Wi-Fi 和流量之间切换、开关代理/VPN 时换），流量是不是走着代理/VPN——
 * 默认网络是 VPN，或者 app 现在用着 HTTP 代理（Wi-Fi 设置里的，或者全局设的）就算。默认网络和代理都是按 app 算的，代理/VPN 设了"这个 app 不走"时就不算
 */
internal class NetworkWatch(context: Context) {
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val networkState = MutableStateFlow(connectivity.activeNetwork)
    private val proxiedState = MutableStateFlow(proxied(connectivity.activeNetwork))

    /** 现在用的网络，没有网时为 null */
    val network: StateFlow<Network?> = networkState

    val proxied: StateFlow<Boolean> = proxiedState

    init {
        connectivity.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                networkState.value = network
            }

            override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
                proxiedState.value = proxied(capabilities)
            }

            override fun onLinkPropertiesChanged(network: Network, properties: LinkProperties) {
                proxiedState.value = proxied(connectivity.getNetworkCapabilities(network))
            }

            override fun onLost(network: Network) {
                networkState.value = connectivity.activeNetwork
                proxiedState.value = proxied(connectivity.activeNetwork)
            }
        })
    }

    private fun proxied(network: Network?): Boolean = network != null && proxied(connectivity.getNetworkCapabilities(network))

    private fun proxied(capabilities: NetworkCapabilities?): Boolean =
        capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true || connectivity.defaultProxy != null
}
