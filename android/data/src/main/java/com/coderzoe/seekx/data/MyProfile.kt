package com.coderzoe.seekx.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import com.coderzoe.seekx.core.Introduction
import com.coderzoe.seekx.core.NodeSeek
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.withContext

private const val LOGIN_MESSAGE = "登录后才能编辑资料"

/** 选好的头像原图：bitmap 已经摆正、可能缩小过；minSide 是裁的正方形在 bitmap 上最小多大，网页最多放大到原图一个像素对头像一个像素 */
class AvatarSource internal constructor(val bitmap: Bitmap, val minSide: Float)

/** 在 [AvatarSource.bitmap] 上裁的正方形，单位是它的像素 */
data class AvatarCrop(val left: Float, val top: Float, val side: Float)

/** 我的资料，照网页设置页的"个人信息"：Bio、签名、Readme 三项一起存，头像单独上传，存好或换了头像后 [changes] 来一次 */
class MyProfile internal constructor(
    private val context: Context,
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val images: SiteImages,
) {
    private val changed = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    val changes: SharedFlow<Unit> = changed

    suspend fun load(): Introduction {
        val uid = sessionStore.requireUser(LOGIN_MESSAGE).uid
        return site.read(NodeSeek.introductionUrl(uid), parse = NodeSeek::parseIntroduction)
    }

    /**
     * 改一项再存：三项在站点上是一起存的，所以先取站点上现在的三项，用 change 只改正在改的那一项再交，
     * 别处（比如网页上）这期间改过的另两项不会被盖掉；交之前照网页检查签名，返回存好的三项
     */
    suspend fun save(change: (Introduction) -> Introduction): Introduction {
        val next = change(load())
        NodeSeek.signatureProblem(next.signature)?.let { throw CheckFailed(it) }
        NodeSeek.checkIntroductionSaved(site.post(NodeSeek.introductionRequest(next)))
        changed.tryEmit(Unit)
        return next
    }

    /** 读出选的图，照网页检查能不能当头像：不是图片、太大、太小时抛出带网页原话的 ImageError */
    suspend fun openAvatar(uri: Uri): AvatarSource = withContext(Dispatchers.IO) {
        val resolver = context.contentResolver
        val type = resolver.getType(uri)
        val length = resolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1L
        if (length >= 0) NodeSeek.avatarFileProblem(type, length)?.let { throw ImageError(it) }
        val bytes = resolver.openInputStream(uri)?.use { it.readBytes() } ?: throw ImageError("读不到这张图片")
        NodeSeek.avatarFileProblem(type, bytes.size.toLong())?.let { throw ImageError(it) }
        val photo = decodePhoto(bytes, AVATAR_DECODE_MAX_SIDE) ?: throw ImageError("无法识别的图片格式")
        NodeSeek.avatarSizeProblem(photo.bitmap.width * photo.sample, photo.bitmap.height * photo.sample)?.let { throw ImageError(it) }
        AvatarSource(photo.bitmap, NodeSeek.AVATAR_SIZE / photo.sample.toFloat())
    }

    /** 照网页裁成 [NodeSeek.AVATAR_SIZE] 见方的 PNG 上传，成功后各处显示的我的头像换成新的，返回裁好的头像 */
    suspend fun uploadAvatar(source: AvatarSource, crop: AvatarCrop): Bitmap {
        val uid = sessionStore.requireUser(LOGIN_MESSAGE).uid
        val (avatar, png) = withContext(Dispatchers.Default) {
            val avatar = render(source.bitmap, crop)
            avatar to ByteArrayOutputStream().also { avatar.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        }
        NodeSeek.checkAvatarUploaded(site.send(NodeSeek.avatarRequest(png)).code)
        images.refresh(NodeSeek.avatarUrl(uid))
        changed.tryEmit(Unit)
        return avatar
    }

    /** 把裁的那块画进头像大小的透明底上，和网页一样 */
    private fun render(bitmap: Bitmap, crop: AvatarCrop): Bitmap {
        val size = NodeSeek.AVATAR_SIZE
        val avatar = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val from = Rect(crop.left.roundToInt(), crop.top.roundToInt(), (crop.left + crop.side).roundToInt(), (crop.top + crop.side).roundToInt())
        Canvas(avatar).drawBitmap(bitmap, from, Rect(0, 0, size, size), Paint(Paint.FILTER_BITMAP_FLAG))
        return avatar
    }
}
