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

/** 换头像，和网页设置页的头像上传一致：裁成 100×100 的 PNG 按表单上传，检查和提示照搬网页 */
internal object Avatars {
    /** 网页裁出来的头像边长 */
    const val SIZE = 100

    private const val MAX_SOURCE_KB = 10240
    private const val UPLOAD_PATH = "/api/avatar/upload"
    private const val TOO_SOON = 429
    private val UPLOADED = setOf(200, 201)

    private const val ONLY_IMAGE = "仅限图片格式"
    private const val TOO_LARGE = "单文件大小不能超过 "
    private const val TOO_SMALL = "图片最低像素为（宽*高）："
    private const val UPLOAD_FAILED = "图片上传失败"
    private const val UPLOAD_TOO_SOON = "上传时间最短间隔为一分钟"

    /** 传好后网页头像组件里的原话 */
    const val UPLOADED_TEXT = "上传成功"

    /** 选的文件能不能用：type 是文件的类型，bytes 是文件大小 */
    fun fileProblem(type: String?, bytes: Long): String? = when {
        type == null || "image" !in type -> ONLY_IMAGE
        bytes / 1024.0 > MAX_SOURCE_KB -> "$TOO_LARGE${MAX_SOURCE_KB}kb"
        else -> null
    }

    /** 原图够不够大，width、height 是原图的像素 */
    fun sizeProblem(width: Int, height: Int): String? = if (width < SIZE || height < SIZE) "$TOO_SMALL$SIZE*$SIZE" else null

    /** 网页的表单：两个固定字段，再是裁好的 PNG，字段名 img */
    fun request(png: ByteArray) = SiteRequest(
        path = UPLOAD_PATH,
        body = null,
        headers = mapOf(Requests.CHALLENGE_HEADER to Requests.CHALLENGE_TOKEN),
        form = SiteForm(listOf("token" to "123456798", "name" to "avatar"), SiteFile("img", "img.png", "image/png", png)),
    )

    /** 上传完按状态码判断，网页不看回复内容。没成功时抛出带网页原话的 [SiteRefusal] */
    fun uploaded(status: Int) {
        when (status) {
            in UPLOADED -> Unit
            TOO_SOON -> throw SiteRefusal(UPLOAD_TOO_SOON)
            else -> throw SiteRefusal(UPLOAD_FAILED)
        }
    }
}
