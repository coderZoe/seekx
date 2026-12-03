package com.coderzoe.seekx.feature.account

import com.coderzoe.seekx.data.CheckFailure
import com.coderzoe.seekx.data.CheckStep
import com.coderzoe.seekx.data.CheckedSite
import com.coderzoe.seekx.data.CloudflareChoice
import com.coderzoe.seekx.data.ConnectionMode
import com.coderzoe.seekx.data.DohServer
import com.coderzoe.seekx.data.HostCheck
import com.coderzoe.seekx.data.NodeAdding
import com.coderzoe.seekx.data.ProxyKind
import com.coderzoe.seekx.data.ProxyServer
import com.coderzoe.seekx.data.StepResult

/* 网络配置几页上的说法 */

internal val CheckedSite.label: String
    get() = when (this) {
        CheckedSite.Site -> "NodeSeek"
        CheckedSite.Images -> "NodeImage 图床"
    }

/** 网络配置页上三种连法的叫法 */
internal val ConnectionMode.title: String
    get() = when (this) {
        ConnectionMode.Direct -> "免代理直连"
        ConnectionMode.Proxy -> "App 代理"
        ConnectionMode.System -> "系统网络"
    }

/** "我"页网络配置那一行右边写的：app 现在实际怎么连 */
internal val ConnectionMode.short: String
    get() = when (this) {
        ConnectionMode.Direct -> "直连"
        ConnectionMode.Proxy -> "代理"
        ConnectionMode.System -> "系统"
    }

internal val ProxyKind.label: String
    get() = when (this) {
        ProxyKind.Http -> "HTTP"
        ProxyKind.Socks5 -> "SOCKS5"
    }

/** 代理服务器那一行右边写的：类型和地址 */
internal val ProxyServer.label: String get() = "${kind.label} · $address"

internal val CheckStep.title: String
    get() = when (this) {
        CheckStep.Keys -> "ECH 公钥"
        CheckStep.Dns -> "DNS 解析"
        CheckStep.ProxyConnect -> "连接代理"
        CheckStep.ProxyTunnel -> "代理转接"
        CheckStep.Tcp -> "TCP 连接"
        CheckStep.Tls -> "TLS 握手"
        CheckStep.Http -> "HTTP 请求"
    }

/** 站点列表里没通时右边写的：卡在哪一步、为什么；连代理那一步没通的都是连不上代理 */
internal val StepResult.Failed.summary: String
    get() = if (step == CheckStep.ProxyConnect) "连不上代理" else when (val failure = failure) {
        is CheckFailure.Polluted -> "DNS 污染"
        CheckFailure.NotResolved -> "DNS 解析失败"
        is CheckFailure.Timeout -> "${step.short}超时"
        CheckFailure.Reset -> "${step.short}被重置"
        CheckFailure.Closed -> "${step.short}被关闭"
        CheckFailure.Refused -> "连接被拒绝"
        CheckFailure.Unreachable -> "网络不可达"
        CheckFailure.Certificate -> "证书不符"
        CheckFailure.ProxyRefused -> "代理拒绝"
        CheckFailure.ProxyAuth -> "代理密码不对"
        CheckFailure.NoKeys -> "公钥查不到"
        CheckFailure.KeysRejected -> "公钥被拒"
        CheckFailure.Other -> "${step.short}失败"
    }

/** 站点详情里一步的说明；直连和走 App 代理时没有 DNS 那一步，连接那一步写上连的节点或代理 */
internal fun HostCheck.detail(result: StepResult): String =
    via?.takeIf { result.step == CheckStep.Tcp || result.step == CheckStep.ProxyConnect }?.let { "$it · ${result.detail}" } ?: result.detail

private val StepResult.detail: String
    get() = when (this) {
        is StepResult.KeysFetched -> "${server.label} · $ms ms"
        is StepResult.Resolved -> address
        is StepResult.Connected -> "$ms ms"
        is StepResult.Tunneled -> "${kind.label} · $ms ms"
        is StepResult.Handshaken -> if (encrypted) "域名已加密 · $ms ms" else "$ms ms"
        is StepResult.Answered -> "$status · $ms ms"
        is StepResult.Failed -> failure.detail
    }

/** 一步没通的原因，写在这一步下面 */
internal val CheckFailure.detail: String
    get() = when (this) {
        is CheckFailure.Polluted -> "已污染 · $address"
        CheckFailure.NotResolved -> "解析失败"
        is CheckFailure.Timeout -> "超时（$seconds 秒）"
        CheckFailure.Reset -> "被重置"
        CheckFailure.Refused -> "被拒绝"
        CheckFailure.Unreachable -> "网络不可达"
        CheckFailure.Closed -> "对方关闭了连接"
        CheckFailure.Certificate -> "证书和域名不符"
        CheckFailure.ProxyRefused -> "代理拒绝转接"
        CheckFailure.ProxyAuth -> "用户名或密码不对"
        CheckFailure.NoKeys -> "${DohServer.entries.joinToString("、") { it.label }}都没查到"
        CheckFailure.KeysRejected -> "公钥过期，被 Cloudflare 拒绝"
        CheckFailure.Other -> "失败"
    }

/** 给 ECH 公钥的加密 DNS 的叫法 */
private val DohServer.label: String
    get() = when (this) {
        DohServer.AliDns -> "阿里 DNS"
        DohServer.DnsPod -> "腾讯 DNS"
    }

/** "Cloudflare 地址"那一行右边写的，auto 是自动优选现在用的节点 */
internal fun cloudflareLabel(choice: CloudflareChoice, auto: String): String = when (choice) {
    CloudflareChoice.Auto -> "自动 · $auto"
    is CloudflareChoice.Fixed -> choice.address
}

/** 往节点列表里加地址没加进去的原因 */
internal val NodeAdding.problem: String?
    get() = when (this) {
        NodeAdding.Added -> null
        NodeAdding.NotIpv4 -> "不是 IPv4 地址"
        NodeAdding.Listed -> "已经在列表里了"
    }

/** 列表里说哪一步时用的短叫法 */
private val CheckStep.short: String
    get() = when (this) {
        CheckStep.Keys -> "公钥"
        CheckStep.Dns -> "DNS "
        CheckStep.ProxyConnect -> "连代理"
        CheckStep.ProxyTunnel -> "转接"
        CheckStep.Tcp -> "连接"
        CheckStep.Tls -> "握手"
        CheckStep.Http -> "请求"
    }
