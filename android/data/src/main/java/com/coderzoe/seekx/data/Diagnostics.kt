package com.coderzoe.seekx.data

import android.net.Uri
import android.util.Log

private const val TAG = "SeekX"

/** 后台做的事没做成、又不用告诉用户时记一条日志：只记做什么、错误的种类和给用户看的那句说明，不记 Cookie、账号和内容 */
internal object Diagnostics {
    fun failed(what: String, e: Throwable) {
        Log.w(TAG, "${what}没做成：${e.javaClass.simpleName}，${e.userMessage()}")
    }

    /** 后台做的事被站点拒绝，reason 是站点的原话 */
    fun refused(what: String, reason: String) {
        Log.w(TAG, "${what}被站点拒绝：$reason")
    }

    /** 请求因为网络出错没做成：where 是哪个地址（[place]），cause 是出错的种类和原文；给用户看的仍然只是"网络连接异常" */
    fun networkFailed(where: String, cause: String) {
        Log.w(TAG, "网络出错：$where，$cause")
    }

    /** 地址里记进日志的部分：域名和路径，不带查询参数 */
    fun place(url: String): String = Uri.parse(url).let { it.host.orEmpty() + it.path.orEmpty() }

    /** 站点嫌请求太快拒绝了一次，what 是为什么事发的请求，rate 是减速后每秒的名额 */
    fun rateLimited(what: String, rate: Double) {
        Log.w(TAG, "站点限速拒绝了「$what」的请求，名额降到每秒 $rate 个")
    }
}
