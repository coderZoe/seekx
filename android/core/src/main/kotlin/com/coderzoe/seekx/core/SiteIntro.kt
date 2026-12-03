package com.coderzoe.seekx.core

/** 站点对自己的介绍和官方的联系方式，照网页页脚的"站内导航""其他平台""联系我们"（2026-12-03 核对） */
object SiteIntro {
    /** 站点的图标：透明底上的黑色圆脸，两边各两道灰弧 */
    const val ICON_URL = "https://${NodeSeek.HOST}/static/image/favicon/android-chrome-192x192.png"

    /** 官网的地址和给人看的写法 */
    const val WEBSITE = "https://${NodeSeek.HOST}"
    const val WEBSITE_NAME = "nodeseek.com"

    /** "关于本站"跳到的帖子：站长写的介绍 */
    const val ABOUT_POST = 68L

    /** "隐私协议"跳到的帖子：隐私协议和服务条款，里面有用户行为规范 */
    const val TERMS_POST = 1L

    /** "商家申请规则"那篇帖子 */
    const val PROVIDER_RULES_POST = 6797L

    /** 电报频道和群组的用户名，地址是 t.me/用户名 */
    const val TELEGRAM_CHANNEL = "nodeseekc"
    const val TELEGRAM_GROUP = "nodeseekg"

    /** "联系我们"里的电报和邮箱，都是站长 Lloyd 本人的 */
    const val CONTACT_TELEGRAM = "nodeseek"
    const val CONTACT_EMAIL = "Lloyd@nodeseek.com"

    /** 用户名在网页上的地址，和在电报 app 里打开它的链接 */
    fun telegramUrl(name: String): String = "https://t.me/$name"
    fun telegramAppUrl(name: String): String = "tg://resolve?domain=$name"
}
