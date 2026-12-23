package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.put

/** 我的资料里能改的三项，和网页设置页"个人信息"的三个框一致：一句话介绍、签名（Markdown 原文）、个人说明（Markdown） */
data class Introduction(val bio: String, val signature: String, val readme: String)

/** 网页设置页的"个人信息"：取和存 Bio、签名、Readme，存时三项一起交，交之前照网页检查签名，提示都是网页的原话 */
internal object Introductions {
    private const val SAVE_PATH = "/api/account/introduction"
    private const val DETAIL = "detail"
    private const val LOAD_FAILED = "获取readme失败"
    private const val SAVE_FAILED = "更新失败"
    const val SAVED = "更新成功"

    private const val NO_QUOTE = "签名不允许使用引用"
    private const val NO_IMAGE = "签名不允许使用图片"
    private const val ONLY_BASIC_UNICODE = "签名只支持Unicode 1.1，不支持扩展emoji："

    /** 网页的取法多要了手机号，app 用不到，不要 */
    fun url(uid: Long) = siteApi("/api/account/getInfo/$uid?readme=1&signature=1")

    fun parse(text: String): Introduction {
        val detail = Responses.accepted(text, LOAD_FAILED)[DETAIL] as? JsonObject ?: throw UnreadableReply()
        return Introduction(
            bio = detail.str("bio").orEmpty(),
            signature = detail.str("signature_markdown").orEmpty(),
            readme = detail.str("readme").orEmpty(),
        )
    }

    fun request(introduction: Introduction) = SiteRequest(
        SAVE_PATH,
        Requests.json {
            put("bio", introduction.bio)
            put("signature", introduction.signature)
            put("readme", introduction.readme)
        },
    )

    fun saved(text: String) {
        Responses.accepted(text, SAVE_FAILED)
    }

    /** 照网页交之前检查签名：转成网页后有引用、图片，或者有基本平面以外的字时不行，提示后面列出这些字；没问题时为 null */
    fun signatureProblem(signature: String): String? {
        val html = Markdown.html(signature)
        if ("<blockquote>" in html) return NO_QUOTE
        if ("<img" in html) return NO_IMAGE
        val extended = signature.codePoints().filter(Character::isSupplementaryCodePoint).toArray()
        return if (extended.isEmpty()) null else ONLY_BASIC_UNICODE + String(extended, 0, extended.size)
    }
}
