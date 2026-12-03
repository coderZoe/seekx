package com.coderzoe.seekx.feature.account

/** 显示绑定的邮箱时打码：@ 前面只露头两个字，其余换成三个星号，@ 和后面照原样；前半段再长，打码后也一样长 */
internal fun maskedEmail(address: String): String {
    val at = address.lastIndexOf('@').takeIf { it >= 0 } ?: address.length
    return address.take(minOf(2, at)) + "***" + address.substring(at)
}
