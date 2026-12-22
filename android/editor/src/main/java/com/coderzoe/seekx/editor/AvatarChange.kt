package com.coderzoe.seekx.editor

import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.AvatarCrop
import com.coderzoe.seekx.data.AvatarSource
import com.coderzoe.seekx.data.MyProfile
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope

/**
 * 换自己的头像：读出选的图、用 app 自己的裁剪层裁、上传，传好后各处的头像跟着换；编辑资料页和自己主页的头像大图共用。
 * 页面用 [rememberAvatarPicker] 打开相册选图，把 [AvatarChangeLayer] 放在最外层；网页的原话交给 onToast
 */
class AvatarChange(private val myProfile: MyProfile, scope: CoroutineScope, actionScope: CoroutineScope, private val onToast: (Toast) -> Unit) {
    /** 选好、正在裁的头像原图，没在裁时为 null */
    internal var source by mutableStateOf<AvatarSource?>(null)
        private set

    /** [source] 裁好的头像传好了，裁剪那一层看到后自己收起 */
    internal var uploaded by mutableStateOf(false)
        private set

    /** 刚换好的头像，换好前为 null */
    var newAvatar by mutableStateOf<Bitmap?>(null)
        private set

    /** 裁剪那一层里的提示 */
    internal val toasts = ToastState()

    private val opening = Work(scope, Throwable::userMessage) { onToast(Toast.failed(it)) }
    private val uploading = Work(actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    /** 正在读选的图 */
    val reading: Boolean get() = opening.running

    /** 正在上传 */
    internal val sending: Boolean get() = uploading.running

    /** 读出选的图，能当头像就打开裁剪；不能时提示网页的原话 */
    internal fun open(uri: Uri) {
        opening.start {
            val picked = myProfile.openAvatar(uri)
            uploaded = false
            source = picked
        }
    }

    /** 上传裁好的头像 */
    internal fun upload(crop: AvatarCrop) {
        val picked = source ?: return
        uploading.start {
            newAvatar = myProfile.uploadAvatar(picked, crop)
            uploaded = true
            onToast(Toast.done(NodeSeek.AVATAR_UPLOADED))
        }
    }

    /** 裁剪那一层收起了 */
    internal fun closed() {
        source = null
        uploaded = false
    }
}

/** 打开系统相册选一张图当头像，选好后交给 change 打开裁剪；返回的函数在点"换头像"时调用 */
@Composable
fun rememberAvatarPicker(change: AvatarChange): () -> Unit {
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> uri?.let(change::open) }
    return remember(picker) { { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) } }
}

/** 选好图后盖满整屏的裁剪层，放在页面最外层；没在裁时什么都不画 */
@Composable
fun AvatarChangeLayer(change: AvatarChange) {
    val source = change.source ?: return
    AvatarCropper(source, uploading = change.sending, uploaded = change.uploaded, toasts = change.toasts, onClosed = change::closed, onDone = change::upload)
}
