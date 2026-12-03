package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/** 图床接受的图片格式，按文件开头的几个字节识别 */
enum class ImageType(val extension: String, val mime: String) {
    Jpeg("jpg", "image/jpeg"),
    Png("png", "image/png"),
    Gif("gif", "image/gif"),
    Bmp("bmp", "image/bmp"),
    Webp("webp", "image/webp"),
}

/** 图床对一次请求的回答：做成了（带结果）、登录失效要重新授权、被拒（带图床给的原因） */
sealed interface ImageHostReply<out T> {
    data class Done<T>(val value: T) : ImageHostReply<T>

    data object LoginExpired : ImageHostReply<Nothing>

    data class Refused(val reason: String) : ImageHostReply<Nothing>
}

/** 图床上我传过的一张图：图床给的编号、文件名、大小（字节，图床没给时为 null），url 是原图地址 */
data class HostedImage(val id: String, val filename: String, val size: Long?, val url: String) {
    /** 缩略图的地址，照图片上传助手：原图地址的 /i/ 换成 /thumb/，文件名去掉扩展名接上 _thumb_medium.webp */
    val thumbnail: String get() = url.replaceFirst("/i/", "/thumb/").replace(THUMB_NAME, "/$1_thumb_medium.webp")
}

/** NodeSeek 给 NodeImage 的一份授权：data、wtf、sign 三项照 NodeSeek 给的原样交给 NodeImage */
class ImageGrant internal constructor(internal val data: JsonElement, internal val wtf: JsonElement, internal val sign: JsonElement)

/** 原图地址里最后的文件名和扩展名 */
private val THUMB_NAME = Regex("/([^/]+)\\.\\w+$")

/** NodeImage 图床，用 NodeSeek 账号授权登录，凭登录状态取的密钥上传；接口和做法参考 NodeImage 图片上传助手（MIT） */
internal object NodeImage {
    /** 向 NodeSeek 要一份给 NodeImage 的授权，NodeSeek 的授权页点 Connect 时就是这样要的（2026-11-26 读两站脚本） */
    val GRANT_URL = siteApi("/api/cAuth?target=NodeImage")
    private const val GRANT_REFUSED = "连接失败"

    const val API_HOST = "api.nodeimage.com"
    const val CDN_HOST = "cdn.nodeimage.com"

    /** 把授权交给 NodeImage 核对，核对过就登录了，NodeImage 首页收到授权后就是这样交的 */
    const val VERIFY_URL = "https://$API_HOST/api/auth/verify"
    private const val VERIFY_REFUSED = "认证失败"

    const val API_KEY_URL = "https://$API_HOST/api/user/api-key"
    const val UPLOAD_URL = "https://$API_HOST/api/upload"

    /** 我传过的全部图片，一次给全 */
    const val LIST_URL = "https://$API_HOST/api/v1/list"
    const val KEY_HEADER = "X-API-Key"
    const val FILE_FIELD = "image"

    /** 超过这个大小的图片先压缩再上传，和插件一致 */
    const val MAX_BYTES = 30L * 1024 * 1024

    private val LOGIN_EXPIRED = Regex("unauthorized|invalid api key|未授权|无效的api密钥", RegexOption.IGNORE_CASE)

    /** 密钥不对时图床回答的状态码 */
    private val LOGIN_EXPIRED_STATUS = setOf(401, 403)

    /** 已登录时返回密钥 */
    fun parseKey(text: String): String? = parseJsonObject(text)?.str("api_key")?.takeIf { it.isNotEmpty() }

    /** NodeSeek 给的授权，不给时抛出带它原话的 [SiteRefusal] */
    fun parseGrant(text: String): ImageGrant {
        val json = Responses.accepted(text, GRANT_REFUSED)
        return ImageGrant(json["data"] ?: throw UnreadableReply(), json["wtf"] ?: throw UnreadableReply(), json["sign"] ?: throw UnreadableReply())
    }

    fun verifyBody(grant: ImageGrant): String = buildJsonObject {
        put("data", grant.data)
        put("wtf", grant.wtf)
        put("sign", grant.sign)
    }.toString()

    /** NodeImage 核对授权的回答：照它的网页，状态码是 2xx 就是登录了，返回 null；否则是它给的原因，没给时是网页的说法 */
    fun verifyProblem(status: Int, text: String): String? =
        if (status in 200..299) null else parseJsonObject(text)?.str("error") ?: VERIFY_REFUSED

    /** 删除一张图片的地址 */
    fun deleteUrl(id: String) = "https://$API_HOST/api/v1/delete/${percentEncodeComponent(id)}"

    /** 上传的回答，做成了是插入正文的 Markdown；status 是回复的状态码 */
    fun parseUpload(status: Int, text: String): ImageHostReply<String> = reply(status, text, refused = "上传失败") { json ->
        (json["links"] as? JsonObject)?.str("markdown")
    }

    /** 我传过的图片，按图床给的顺序；没有原图地址的跳过 */
    fun parseList(status: Int, text: String): ImageHostReply<List<HostedImage>> = reply(status, text, refused = "获取图片列表失败") { json ->
        (json["images"] as? JsonArray)?.filterIsInstance<JsonObject>()?.mapNotNull { item ->
            HostedImage(
                id = (item["image_id"] as? JsonPrimitive)?.content ?: return@mapNotNull null,
                filename = item.str("filename").orEmpty(),
                size = item.long("size"),
                url = (item["links"] as? JsonObject)?.str("direct") ?: return@mapNotNull null,
            )
        }
    }

    fun parseDelete(status: Int, text: String): ImageHostReply<Unit> = reply(status, text, refused = "删除失败") { }

    /** 图床的回答：状态码或原因说明密钥不对时是登录失效，success 为真且 value 读得出结果时是做成了，否则是被拒，原因用图床的原话，没说时用 refused */
    private fun <T : Any> reply(status: Int, text: String, refused: String, value: (JsonObject) -> T?): ImageHostReply<T> {
        if (status in LOGIN_EXPIRED_STATUS) return ImageHostReply.LoginExpired
        val json = parseJsonObject(text) ?: throw UnreadableReply()
        val found = if (json.bool("success") == true) value(json) else null
        if (found != null) return ImageHostReply.Done(found)
        val reason = json.str("error") ?: refused
        return if (LOGIN_EXPIRED.containsMatchIn(reason)) ImageHostReply.LoginExpired else ImageHostReply.Refused(reason)
    }

    /** 按开头的字节识别图片格式，认不出时为 null */
    fun imageType(head: ByteArray): ImageType? = when {
        head.startsWith(0xFF, 0xD8, 0xFF) -> ImageType.Jpeg
        head.startsWith(0x89, 0x50, 0x4E, 0x47) -> ImageType.Png
        head.startsWith(0x47, 0x49, 0x46, 0x38) -> ImageType.Gif
        head.startsWith(0x42, 0x4D) -> ImageType.Bmp
        head.size >= 12 && String(head, 0, 4, Charsets.US_ASCII) == "RIFF" && String(head, 8, 4, Charsets.US_ASCII) == "WEBP" -> ImageType.Webp
        else -> null
    }

    /** 上传的图片插入正文的写法：单独占一行，和插件一致 */
    fun imageSnippet(markdown: String) = "\n$markdown\n"

    private fun ByteArray.startsWith(vararg bytes: Int) =
        size >= bytes.size && bytes.indices.all { this[it] == bytes[it].toByte() }
}
