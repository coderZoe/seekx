package com.coderzoe.seekx.core

import org.jsoup.Jsoup
import org.jsoup.nodes.Element

/** 合作商家：名字（网页写在链接的提示里）、商家在站点上的 uid，logo 是标志图片的地址 */
data class Provider(val name: String, val uid: Long, val logo: String?)

/** 合作商家页：商家按网页的顺序，note 是下面写申请方式的那段 */
data class ProvidersPage(val providers: List<Provider>, val note: List<Inline>)

/** 友站：名字、网址，avatar 是头像图片的地址 */
data class FriendSite(val name: String, val url: String, val avatar: String?) {
    /** 列表里写的网址：去掉开头的 http(s):// 和最后的斜杠 */
    val address: String get() = url.removePrefix("https://").removePrefix("http://").trimEnd('/')
}

/** 友站链接页：友站按网页的顺序，note 是下面写交换友链方式的那段 */
data class FriendsPage(val sites: List<FriendSite>, val note: List<Inline>)

/** 网页的合作商家页（/providers）和友站链接页（/friends） */
internal object Partners {
    val PROVIDERS_PAGE = sitePage("/providers")
    val FRIENDS_PAGE = sitePage("/friends")

    /** 每格是一个指向商家主页的标志 */
    fun providers(html: String): ProvidersPage {
        val box = container(html, ".nsk-providers")
        val providers = box.select(".provider a").mapNotNull { link ->
            val uid = Members.spaceLink(link.attr("href")) ?: return@mapNotNull null
            Provider(link.attr("title"), uid, image(link))
        }
        return ProvidersPage(providers, note(box))
    }

    /** 每格是指向友站的头像和名字 */
    fun friends(html: String): FriendsPage {
        val box = container(html, ".nsk-friends")
        val sites = box.select(".friends-container a").map { link ->
            FriendSite(link.selectFirst("p")?.text() ?: link.attr("title"), link.absUrl("href"), image(link))
        }
        return FriendsPage(sites, note(box))
    }

    /** 放内容的那一块，没有时是页面变了 */
    private fun container(html: String, selector: String): Element =
        Jsoup.parse(html, NodeSeek.BASE_URL).selectFirst(selector) ?: throw UnreadableReply()

    private fun image(link: Element): String? = link.selectFirst("img")?.absUrl("src")?.ifEmpty { null }

    /** 内容块下面的说明段落，带着里面的链接 */
    private fun note(box: Element): List<Inline> =
        box.children().filter { it.tagName() == "p" }.flatMap { ContentParser(null).parseBlocks(it) }.flatInlines()
}
