package com.coderzoe.seekx.ui

import android.content.Context
import android.content.Intent
import android.net.Uri

/** 打开别的应用的页面，打不开时返回 false：没有应用能打开、对方不让别的应用打开、地址是系统不许交给别的应用的（file:） */
fun Context.tryStart(intent: Intent): Boolean = try {
    startActivity(intent)
    true
} catch (_: RuntimeException) {
    false
}

/** 用系统打开地址，打不开时交给 onToast 一条提示 */
fun Context.openOrToast(url: String, onToast: (Toast) -> Unit) {
    if (!tryStart(Intent(Intent.ACTION_VIEW, Uri.parse(url)))) onToast(Toast.failed("没有应用能打开这个链接"))
}

/** 把网址交给系统的分享面板 */
fun Context.shareLink(url: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, url)
    startActivity(Intent.createChooser(send, null))
}
