package com.coderzoe.seekx.data

import java.net.Inet4Address
import java.net.InetAddress
import kotlin.random.Random

/**
 * Cloudflare 的 IPv4 地址段，照 Cloudflare 公布的清单（https://www.cloudflare.com/ips-v4，2026-12-02 核对）。
 * 系统 DNS 给 Cloudflare 上的站点的地址不在这些段里，就是被污染了；找更快的节点时从这些段里挑地址测
 */
internal object CloudflareRanges {
    private val ranges = listOf(
        "173.245.48.0/20", "103.21.244.0/22", "103.22.200.0/22", "103.31.4.0/22",
        "141.101.64.0/18", "108.162.192.0/18", "190.93.240.0/20", "188.114.96.0/20",
        "197.234.240.0/22", "198.41.128.0/17", "162.158.0.0/15", "104.16.0.0/13",
        "104.24.0.0/14", "172.64.0.0/13", "131.0.72.0/22",
    ).map(::Range)

    /** 这个地址是不是 Cloudflare 的 */
    fun contains(address: InetAddress): Boolean {
        if (address !is Inet4Address) return false
        val value = address.toInt()
        return ranges.any { value and it.mask == it.base }
    }

    /** 每个段按 [SCAN_BLOCK_BITS] 切成一块块，每块随机挑一个地址（不挑块里的第一个），比一块还小的段整段算一块 */
    fun spread(random: Random = Random.Default): List<InetAddress> = ranges.flatMap { it.spread(SCAN_BLOCK_BITS, random) }

    private class Range(cidr: String) {
        private val bits = cidr.substringAfter('/').toInt()
        val mask: Int = if (bits == 0) 0 else -1 shl (32 - bits)
        val base: Int = InetAddress.getByName(cidr.substringBefore('/')).toInt() and mask

        fun spread(blockBits: Int, random: Random): List<InetAddress> {
            val cut = maxOf(bits, blockBits)
            val blockSize = 1L shl (32 - cut)
            return List(1 shl (cut - bits)) { block -> (base + (block * blockSize + 1 + random.nextLong(blockSize - 1)).toInt()).toAddress() }
        }
    }
}

private fun InetAddress.toInt(): Int = address.fold(0) { value, byte -> (value shl 8) or (byte.toInt() and 0xFF) }

private fun Int.toAddress(): InetAddress = InetAddress.getByAddress(ByteArray(4) { i -> (this shr (24 - 8 * i)).toByte() })
