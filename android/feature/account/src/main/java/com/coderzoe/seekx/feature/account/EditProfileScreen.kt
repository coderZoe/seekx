package com.coderzoe.seekx.feature.account

import android.graphics.Bitmap
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.Introduction
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.editor.AvatarChange
import com.coderzoe.seekx.editor.AvatarChangeLayer
import com.coderzoe.seekx.editor.EditorPage
import com.coderzoe.seekx.editor.EditorTools
import com.coderzoe.seekx.editor.InlineToolStrip
import com.coderzoe.seekx.editor.StartFocus
import com.coderzoe.seekx.editor.rememberAvatarPicker
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.FormTextArea
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.RisingLayer
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingStatus
import com.coderzoe.seekx.ui.Signature
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.groupedCard
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.pageWidth


private val AVATAR_SIZE = 88.dp
private val BADGE_SIZE = 28.dp
private val BADGE_ICON_SIZE = 14.dp

/** 相机角标外面一圈底色，把角标和头像隔开 */
private val BADGE_RING = 2.dp
private val PREVIEW_AVATAR_SIZE = 28.dp
private val PREVIEW_SHAPE = RoundedCornerShape(14.dp)

/** 编辑资料页：上面是大头像，下面 Bio、签名、Readme 各一行，点一行升起这一项的编辑层 */
@Composable
fun EditProfileScreen(forum: Forum, onBack: () -> Unit) {
    val session by forum.login.session.collectAsStateWithLifecycle()
    val vm: EditProfileViewModel = viewModel { EditProfileViewModel(forum) }
    val introduction = vm.introduction
    val avatar = vm.avatar
    val user = session.user
    val pickAvatar = rememberAvatarPicker(avatar)

    Box(Modifier.fillMaxSize()) {
        Scaffold(
            topBar = {
                TopBar(title = { Text("编辑资料") }, navigation = { BackButton(onBack) }, color = MaterialTheme.colorScheme.groupedBackground)
            },
            snackbarHost = { ToastHost(vm.toasts) },
            containerColor = MaterialTheme.colorScheme.groupedBackground,
        ) { padding ->
            Column(Modifier.padding(padding).fillMaxSize().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                val width = Modifier.pageWidth()
                AvatarPicker(user?.uid, avatar.newAvatar, busy = avatar.reading, onPick = pickAvatar)
                IntroductionCard(introduction.loaded, introduction.failure, introduction::open, introduction::load)
            }
        }
        val editing = introduction.editing
        RisingLayer(editing.takeIf { it != IntroductionField.Readme }) { field ->
            FieldLayer(
                field = field,
                open = editing != null,
                text = introduction.text,
                saving = introduction.submitting,
                onSave = introduction::save,
                onClose = introduction::close,
                uid = user?.uid,
                name = nameOrUid(user?.name, user?.uid),
                toasts = introduction.toasts,
            )
        }
        RisingLayer(visible = editing == IntroductionField.Readme) {
            EditorPage(
                session = introduction.readmeSession,
                open = editing == IntroductionField.Readme,
                tools = vm.tools,
                submitting = introduction.submitting,
                onSubmit = introduction::save,
                onClose = introduction::close,
                toasts = introduction.toasts,
                header = {},
                accessory = {},
                startFocus = StartFocus.Content,
            )
        }
    }
    AvatarChangeLayer(avatar)
}

/** 头像和右下角的相机角标，点了选图，刚换好时显示裁好的那张（newAvatar） */
@Composable
private fun AvatarPicker(uid: Long?, newAvatar: Bitmap?, busy: Boolean, onPick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val image = remember(newAvatar) { newAvatar?.asImageBitmap() }
    Column(Modifier.padding(top = 16.dp, bottom = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(AVATAR_SIZE).clickable(onClickLabel = "更换头像", enabled = !busy, interactionSource = null, indication = ButtonPress, onClick = onPick)) {
            if (image != null) {
                Image(image, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().clip(CircleShape))
            } else {
                Avatar(uid, AVATAR_SIZE)
            }
            Box(
                Modifier
                    .align(Alignment.BottomEnd)
                    .size(BADGE_SIZE)
                    .border(BADGE_RING, scheme.groupedBackground, CircleShape)
                    .padding(BADGE_RING)
                    .background(scheme.primary, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                if (busy) {
                    ArcSpinner(BADGE_ICON_SIZE, scheme.onPrimary)
                } else {
                    Icon(painterResource(R.drawable.ic_camera), contentDescription = null, tint = scheme.onPrimary, modifier = Modifier.size(BADGE_ICON_SIZE))
                }
            }
        }
        Text("点头像更换", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
    }
}

/** 三项各一行；还没取到时是"正在加载…"，取不到时写原因、点了重试 */
@Composable
private fun IntroductionCard(
    introduction: Introduction?,
    failure: String?,
    onOpen: (IntroductionField) -> Unit,
    onRetry: () -> Unit,
) {
    GroupCard {
        if (introduction != null) {
            IntroductionField.entries.forEachIndexed { index, field ->
                if (index > 0) SettingDivider()
                ValueRow(field.title, field.read(introduction).oneLine().ifEmpty { "未填写" }) { onOpen(field) }
            }
        } else {
            SettingStatus(failure, onRetry)
        }
    }
}

/** Bio、签名的编辑层：顶栏左边关掉、右边保存，下面是输入框（没打字时框里是网页的提示字），签名的输入框里下面是格式工具，框下面多一块"预览" */
@Composable
private fun FieldLayer(
    field: IntroductionField,
    open: Boolean,
    text: TextFieldState,
    saving: Boolean,
    onSave: () -> Unit,
    onClose: () -> Unit,
    uid: Long?,
    name: String,
    toasts: ToastState,
) {
    val focus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val scheme = MaterialTheme.colorScheme
    BackHandler(enabled = open, onBack = onClose)
    LaunchedEffect(open) {
        if (open) {
            focus.requestFocus()
        } else {
            focusManager.clearFocus(force = true)
            keyboard?.hide()
        }
    }
    Surface(Modifier.fillMaxSize(), color = scheme.groupedBackground) {
        Box(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))) {
            Column(Modifier.fillMaxSize()) {
                TopBar(
                    title = { Text(field.title) },
                    navigation = { PlainIconButton(onClick = onClose) { Icon(Icons.Filled.Close, contentDescription = "关闭") } },
                    actions = { PlainTextButton("保存", onSave, busy = saving) },
                    color = scheme.groupedBackground,
                )
                Column(
                    Modifier.fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    val width = Modifier.pageWidth()
                    when (field) {
                        IntroductionField.Bio -> FormField(text, width.padding(top = 12.dp).focusRequester(focus), placeholder = field.placeholder)
                        else -> FormTextArea(text, width.padding(top = 12.dp), placeholder = field.placeholder, focus = focus) {
                            InlineToolStrip(text, Modifier.padding(horizontal = 6.dp), chatTo = uid)
                        }
                    }
                    if (field == IntroductionField.Signature) SignaturePreview(uid, name, text.text.toString(), width.padding(top = 24.dp, bottom = 16.dp))
                }
            }
            ToastHost(toasts, Modifier.align(Alignment.BottomCenter))
        }
    }
}

/** 签名的预览：一层楼的作者、一句正文，下面是签名，和楼层下面的签名一样画 */
@Composable
private fun SignaturePreview(uid: Long?, name: String, signature: String, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    val inlines = remember(signature) { NodeSeek.signatureInlines(signature) }
    val context = remember { ContentContext() }
    Column(modifier) {
        Text("预览", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant, modifier = Modifier.padding(start = 4.dp, bottom = 8.dp))
        Surface(shape = PREVIEW_SHAPE, color = scheme.groupedCard, modifier = Modifier.fillMaxWidth()) {
            Column(Modifier.padding(14.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Avatar(uid, PREVIEW_AVATAR_SIZE)
                    Text(name, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold))
                }
                Text("这是一层回复的正文。", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 8.dp))
                if (inlines.isNotEmpty()) Signature(inlines, context)
            }
        }
    }
}

/** 一行里显示的样子：换行和连着的空白并成一个空格 */
private fun String.oneLine(): String = trim().replace(Regex("\\s+"), " ")

/** 编辑资料页：改三项文字和换头像各是一件事，这里只把它们放在一起 */
internal class EditProfileViewModel(forum: Forum) : ViewModel() {
    val toasts = ToastState()
    val introduction = IntroductionEditor(forum.myProfile, viewModelScope, forum.actionScope, toasts::show)
    val avatar = AvatarChange(forum.myProfile, viewModelScope, forum.actionScope, toasts::show)

    /** Readme 用的整页编辑器的工具：表情、图片上传 */
    val tools = EditorTools(forum, viewModelScope)
}
