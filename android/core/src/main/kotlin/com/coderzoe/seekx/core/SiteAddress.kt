package com.coderzoe.seekx.core

/** 要读的站点地址，由地址自己说明是网页还是接口、读的时候要不要带网页那样的请求签名 */
sealed interface SiteAddress {
    val url: String

    val signed: Boolean get() = false

    /** 站点的网页，内容是 HTML */
    @JvmInline
    value class Page(override val url: String) : SiteAddress

    /** 站点的接口，内容是 JSON */
    data class Api(override val url: String, override val signed: Boolean = false) : SiteAddress
}

/** 正文里的一个链接指向哪里：站内的帖子（可能带楼层）、和某人的私信、用户主页、开奖，或者站外 */
sealed interface SiteLink {
    data class Post(val postId: Long, val floor: Int?) : SiteLink

    data class Chat(val uid: Long) : SiteLink

    data class Member(val uid: Long) : SiteLink

    data class Lottery(val draw: LotteryDraw) : SiteLink

    data class Outside(val url: String) : SiteLink
}

/** 认站内地址：带不带 www、http 还是 https、相对地址都算站内，各种地址的路径由它的主人认 */
internal object SiteLinks {
    private val ORIGIN = Regex("^https?://(?:www\\.)?nodeseek\\.com(?=[/?#]|$)", RegexOption.IGNORE_CASE)

    /** 站内地址的路径，以 / 开头，带着问号和 # 后面的部分；站外地址为 null */
    fun path(url: String): String? {
        if (url.startsWith("/") && !url.startsWith("//")) return url
        val origin = ORIGIN.find(url) ?: return null
        val rest = url.substring(origin.range.last + 1)
        return if (rest.startsWith("/")) rest else "/$rest"
    }

    fun of(url: String): SiteLink =
        Posts.link(url)
            ?: Inbox.chatLink(url)?.let(SiteLink::Chat)
            ?: Members.spaceLink(url)?.let(SiteLink::Member)
            ?: Lottery.parse(url)?.let(SiteLink::Lottery)
            ?: SiteLink.Outside(url)
}

internal fun sitePage(path: String) = SiteAddress.Page(NodeSeek.BASE_URL + path)

/** 网页的设置页，页面里带着分区和登录信息：自定义首页版块、绑定的邮箱、发验证码前的人机验证都在这一页 */
internal val SITE_SETTING_PAGE = sitePage("/setting")

/** 正文里提及一个人的链接，后面接网址编码的名字 */
internal const val MENTION_PATH = "/member?t="

internal fun siteApi(path: String, signed: Boolean = false) = SiteAddress.Api(NodeSeek.BASE_URL + path, signed)
