package com.coderzoe.seekx.data

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import com.coderzoe.seekx.core.HostedImage
import com.coderzoe.seekx.core.ImageGrant
import com.coderzoe.seekx.core.ImageHostReply
import com.coderzoe.seekx.core.ImageType
import com.coderzoe.seekx.core.NodeSeek
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.ByteArrayOutputStream

/** 图床密钥存在哪个加密文件里，一个账号的密钥名叫 KEY_ENTRY_PREFIX 加 uid */
private const val KEY_SECRETS = "image-host"
private const val KEY_ENTRY_PREFIX = "nodeimage-"

private const val HEAD_BYTES = 12
private const val BYTES_PER_MB = 1024 * 1024
private const val JSON_TYPE = "application/json"

/** NodeImage 核对过授权、却读不到密钥时给用户看的说明 */
private const val KEY_MISSING = "没有取到 NodeImage 的密钥"

/** NodeImage 图床：用 NodeSeek 账号授权登录后取到这个账号的密钥，按 NodeSeek 账号分开加密存在本机，上传、列出和删除图片时带上；上传的图片格式不被接受时转成 JPEG，超过大小上限时先压缩 */
class ImageHost internal constructor(
    private val context: Context,
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    scope: CoroutineScope,
) {
    private val storedKeys = ImageHostKeys(context)

    /** 读出来过的密钥，第一次用到时才从本机读：解密要用系统密钥库，不放在 app 启动时 */
    private val keys = mutableMapOf<Long, String>()

    /** 换了账号时看本机有没有存这个账号的密钥，只看有没有、不解密 */
    private val authorizedState = AccountState(sessionStore, scope) { who -> who.uid?.let(storedKeys::has) ?: false }

    /** 当前 NodeSeek 账号授权过没有：授权成功、密钥用不了、换账号和退出时跟着变 */
    val authorized: StateFlow<Boolean> = authorizedState.value

    /** 发给图床的请求客户端：只带密钥，不带也不收 Cookie */
    private val api: OkHttpClient by lazy { site.outside(null) }

    /**
     * 用户在原生对话框里确认后调用，照两站网页的做法：用当前账号向 NodeSeek 要一份给 NodeImage 的授权，交给 NodeImage 核对，核对过 NodeImage 就登录了，
     * 再取密钥存到这个账号名下。NodeImage 登录的 Cookie 只在这次授权的内存里。失败时抛出的异常可以用 userMessage 给用户看
     */
    suspend fun authorize() = failing("授权") {
        val owner = sessionStore.identity
        val uid = sessionStore.requireUser("登录后才能上传图片").uid
        val grant = site.read(NodeSeek.IMAGE_GRANT_URL, on = site.session, parse = NodeSeek::parseImageGrant)
        val client = site.outside(MemoryCookies())
        signIn(client, grant)
        val key = fetchKey(client) ?: throw ImageError(KEY_MISSING)
        keys[uid] = key
        storedKeys.put(uid, key)
        authorizedState.update(owner) { true }
    }

    /** 用 client 把授权交给 NodeImage 核对，登录的 Cookie 收在 client 里；不让登录时抛出带它原话的 ImageError */
    private suspend fun signIn(client: OkHttpClient, grant: ImageGrant) {
        val request = Request.Builder().url(NodeSeek.IMAGE_VERIFY_URL).post(NodeSeek.imageVerifyBody(grant).toRequestBody(JSON_TYPE.toMediaType()).sentOnce()).header("Accept", JSON_TYPE).build()
        val (code, text) = client.call(request) { it.code to it.body.string() }
        NodeSeek.imageVerifyProblem(code, text)?.let { throw ImageError(it) }
    }

    /** 带着 client 里 NodeImage 的登录取密钥，没登录时为 null */
    private suspend fun fetchKey(client: OkHttpClient): String? {
        val text = client.call(Request.Builder().url(NodeSeek.IMAGE_KEY_URL).header("Accept", JSON_TYPE).build()) { it.body.string() }
        return NodeSeek.parseImageKey(text)
    }

    /** 上传一张图片，返回插入正文的 Markdown。登录失效时清掉密钥。没传成时给用户看的说明前面带上"图片上传失败" */
    suspend fun upload(uri: Uri): String = failing("图片上传") {
        val (bytes, type) = withContext(Dispatchers.IO) { prepare(uri) }
        val body = MultipartBody.Builder()
            .setType(MultipartBody.FORM)
            .addFormDataPart(NodeSeek.IMAGE_FILE_FIELD, "image.${type.extension}", bytes.toRequestBody(type.mime.toMediaType()))
            .build()
        call(Request.Builder().url(NodeSeek.IMAGE_UPLOAD_URL).post(body.sentOnce()), NodeSeek::parseImageUpload)
    }

    /** 当前账号在图床上传过的全部图片，按图床给的顺序 */
    suspend fun images(): List<HostedImage> = failing("获取图片列表") {
        call(Request.Builder().url(NodeSeek.IMAGE_LIST_URL), NodeSeek::parseImageList)
    }

    /** 删除图床上的一张图片，删了就找不回来 */
    suspend fun delete(id: String) = failing("删除图片") {
        call(Request.Builder().url(NodeSeek.imageDeleteUrl(id)).delete(), NodeSeek::parseImageDelete)
    }

    /** 带上当前账号的密钥发给图床，读回答：做成了返回结果，没有能用的密钥或被图床拒绝时记成没授权，被拒时把图床的原因交给用户 */
    private suspend fun <T> call(request: Request.Builder, parse: (Int, String) -> ImageHostReply<T>): T {
        val owner = sessionStore.identity
        val current = currentKey(owner) ?: unauthorized(owner)
        val sent = request.header(NodeSeek.IMAGE_KEY_HEADER, current).header("Accept", JSON_TYPE).build()
        val (code, text) = api.call(sent) { it.code to it.body.string() }
        return when (val reply = parse(code, text)) {
            is ImageHostReply.Done -> reply.value
            ImageHostReply.LoginExpired -> {
                forgetKey(owner)
                unauthorized(owner)
            }
            is ImageHostReply.Refused -> throw ImageError(reply.reason)
        }
    }

    private fun currentKey(owner: Identity): String? {
        val uid = owner.uid ?: return null
        return keys[uid] ?: storedKeys.get(uid)?.also { keys[uid] = it }
    }

    /** 图床不认 owner 的密钥了，不再留着 */
    private fun forgetKey(owner: Identity) {
        val uid = owner.uid ?: return
        keys.remove(uid)
        storedKeys.remove(uid)
    }

    /** owner 没有能用的密钥（没存、这次读不出或被图床拒绝）：记成没授权，下次上传或管理前重新授权 */
    private fun unauthorized(owner: Identity): Nothing {
        authorizedState.update(owner) { false }
        throw ImageLoginRequired()
    }

    /** 读出图片，转成图床接受的格式和大小 */
    private fun prepare(uri: Uri): Pair<ByteArray, ImageType> {
        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: throw ImageError("读不到这张图片")
        val type = NodeSeek.imageType(bytes.copyOf(minOf(bytes.size, HEAD_BYTES)))
        return when {
            type == null -> reencode(bytes, ImageType.Jpeg)
            bytes.size > NodeSeek.IMAGE_MAX_BYTES && type != ImageType.Gif -> reencode(bytes, type)
            bytes.size > NodeSeek.IMAGE_MAX_BYTES -> throw ImageError("动图超过 ${NodeSeek.IMAGE_MAX_BYTES / BYTES_PER_MB} MB，无法上传")
            else -> bytes to type
        }
    }

    /** 重新编码，PNG 也转成 JPEG */
    private fun reencode(bytes: ByteArray, type: ImageType): Pair<ByteArray, ImageType> {
        val bitmap = decodePhoto(bytes)?.bitmap ?: throw ImageError("无法识别的图片格式")
        val target = if (type == ImageType.Webp) ImageType.Webp else ImageType.Jpeg
        val format = if (target == ImageType.Webp) webpFormat() else Bitmap.CompressFormat.JPEG
        val output = ByteArrayOutputStream()
        bitmap.compress(format, IMAGE_COMPRESS_QUALITY, output)
        bitmap.recycle()
        return output.toByteArray() to target
    }

    @Suppress("DEPRECATION")
    private fun webpFormat() =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) Bitmap.CompressFormat.WEBP_LOSSY else Bitmap.CompressFormat.WEBP
}

/** 按 NodeSeek 账号加密存在本机的图床密钥 */
internal class ImageHostKeys(context: Context) {
    private val secrets = SecretStore(context, KEY_SECRETS)

    /** 存没存 uid 这个账号的密钥，只看有没有、不解密 */
    fun has(uid: Long): Boolean = secrets.contains(entry(uid))

    /** uid 这个账号的密钥，没存或解不开时为 null */
    fun get(uid: Long): String? = secrets.get(entry(uid))

    fun put(uid: Long, key: String) = secrets.put(entry(uid), key)

    fun remove(uid: Long) = secrets.remove(entry(uid))

    private fun entry(uid: Long) = KEY_ENTRY_PREFIX + uid
}
