package com.coderzoe.seekx.ui

import android.Manifest
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isUnspecified
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import coil3.compose.AsyncImage
import kotlinx.coroutines.launch

private const val MAX_SCALE = 6f
private const val DOUBLE_TAP_SCALE = 2.5f
private val BAR_SPINNER = 14.dp
private val BAR_SHADE_TAIL = 16.dp

/** 保存后的提示离屏幕底边多远 */
private val TOAST_GAP = 24.dp

/** 全屏看一张图：双指缩放，放大后拖动挪图，双击放大或还原，单击或返回关闭，长按弹出保存 */
@Composable
fun ImageViewer(url: String, onDismiss: () -> Unit) {
    var menu by remember { mutableStateOf<String?>(null) }
    ViewerDialog(onDismiss) { close ->
        ZoomableImage(url, onTap = close, onLongPress = { menu = url }) {}
        ImageSaveMenu(menu, onClose = { menu = null }, Modifier.align(Alignment.BottomCenter))
    }
}

/** 全屏看一组图，从第 start 张（从 0 数）开始：左右滑换图，双指缩放、放大后拖动挪图，双击放大或还原，单击或返回关闭，长按弹出保存；停在最后一张时调 onReachEnd，loadingMore 为 true 时计数后面转圈。copyable 时长按菜单里多一项"复制链接"，有 onDelete 时多一项"删除"，参数是第几张 */
@Composable
fun ImageViewer(
    urls: List<String>,
    start: Int,
    onDismiss: () -> Unit,
    loadingMore: Boolean = false,
    onReachEnd: () -> Unit = {},
    copyable: Boolean = false,
    onDelete: ((Int) -> Unit)? = null,
) {
    val pager = rememberPagerState(initialPage = start) { urls.size }
    var zoomed by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf<Int?>(null) }
    val reachEnd by rememberUpdatedState(onReachEnd)
    LaunchedEffect(pager, urls.size, loadingMore) {
        if (!loadingMore) snapshotFlow { pager.settledPage }.collect { page -> if (page == urls.lastIndex) reachEnd() }
    }
    ViewerDialog(onDismiss) { close ->
        HorizontalPager(pager, Modifier.fillMaxSize(), userScrollEnabled = !zoomed, beyondViewportPageCount = 1) { page ->
            ZoomableImage(urls[page], onTap = close, onLongPress = { menu = page }) { if (page == pager.currentPage) zoomed = it }
        }
        ViewerBar(pager.currentPage + 1, urls.size, loadingMore, close, Modifier.align(Alignment.TopStart))
        val page = menu
        ImageSaveMenu(
            url = page?.let(urls::getOrNull),
            onClose = { menu = null },
            modifier = Modifier.align(Alignment.BottomCenter),
            copyable = copyable,
            onDelete = onDelete?.let { delete -> { page?.let(delete) } },
        )
    }
}

/** 长按大图弹出的菜单和保存后的提示，放在看大图的对话框里，modifier 定提示的位置：url 不为 null 时弹出菜单，选"保存图片"就存进相册；安卓 9 及以下先申请存储权限，拒绝了提示要这个权限，系统不再询问时弹框，"去设置"打开本 app 的系统设置页；copyable 时多一项"复制链接"，有 onDelete 时最后多一项"删除" */
@Composable
fun ImageSaveMenu(url: String?, onClose: () -> Unit, modifier: Modifier = Modifier, copyable: Boolean = false, onDelete: (() -> Unit)? = null) {
    val context = LocalContext.current
    val activity = LocalActivity.current
    val scope = rememberCoroutineScope()
    val toasts = rememberToastState()
    var waiting by remember { mutableStateOf<String?>(null) }
    var needsSettings by remember { mutableStateOf(false) }

    fun save(target: String) {
        scope.launch { toasts.show(saveToGallery(context, target).toast()) }
    }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val target = waiting ?: return@rememberLauncherForActivityResult
        waiting = null
        when {
            granted -> save(target)
            activity?.shouldShowRequestPermissionRationale(Manifest.permission.WRITE_EXTERNAL_STORAGE) == true ->
                toasts.show(Toast.failed("需要存储权限才能保存图片"))
            else -> needsSettings = true
        }
    }

    val copy = rememberCopyText(toasts::show)
    if (url != null) {
        ActionSheet(
            title = null,
            onDismiss = onClose,
            actions = listOfNotNull(
                DialogAction("保存图片") {
                    if (needsStoragePermission(context)) {
                        waiting = url
                        permission.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                    } else {
                        save(url)
                    }
                },
                if (copyable) DialogAction("复制链接") { copy("图片链接", url) } else null,
                onDelete?.let { DialogAction("删除", destructive = true, onClick = it) },
            ),
        )
    }
    if (needsSettings) {
        Alert(
            onDismiss = { needsSettings = false },
            title = "无法保存图片",
            message = "需要存储权限才能把图片存进相册，请到系统设置里打开。",
            actions = listOf(
                DialogAction("取消") {},
                DialogAction("去设置") { if (!openAppSettings(context)) toasts.show(Toast.failed("打不开系统设置")) },
            ),
        )
    }
    ToastHost(toasts, modifier.navigationBarsPadding().padding(bottom = TOAST_GAP))
}

/** 一张能缩放的图：双指缩放，放大后拖动挪图、不拖出图外，双击放大或还原，单击调 onTap，长按调 onLongPress，onZoomed 告诉外面是不是放大着 */
@Composable
private fun ZoomableImage(url: String, onTap: () -> Unit, onLongPress: () -> Unit, onZoomed: (Boolean) -> Unit) {
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    var frame by remember { mutableStateOf(Size.Zero) }
    var natural by remember { mutableStateOf(Size.Unspecified) }
    val zoomed by rememberUpdatedState(onZoomed)
    val tap by rememberUpdatedState(onTap)
    val longPress by rememberUpdatedState(onLongPress)
    val haptics = rememberHaptics()

    /** 放大到 zoom 倍、挪到 at：挪动的距离限制在 [reach] 以内 */
    fun place(zoom: Float, at: Offset) {
        val limit = reach(fitted(natural, frame), frame, zoom)
        scale = zoom
        offset = Offset(at.x.coerceIn(-limit.x, limit.x), at.y.coerceIn(-limit.y, limit.y))
    }

    val transform = rememberTransformableState { zoom, pan, _ -> place((scale * zoom).coerceIn(1f, MAX_SCALE), offset + pan) }
    LaunchedEffect(Unit) { snapshotFlow { scale > 1f }.collect { zoomed(it) } }
    AsyncImage(
        model = url,
        contentDescription = null,
        contentScale = ContentScale.Fit,
        onSuccess = { natural = it.painter.intrinsicSize },
        modifier = Modifier
            .fillMaxSize()
            .onSizeChanged { frame = it.toSize() }
            .pointerInput(Unit) {
                detectTapGestures(
                    onTap = { tap() },
                    onDoubleTap = { place(if (scale > 1f) 1f else DOUBLE_TAP_SCALE, Offset.Zero) },
                    onLongPress = {
                        haptics.longPress()
                        longPress()
                    },
                )
            }
            .transformable(transform, canPan = { scale > 1f })
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
                translationX = offset.x
                translationY = offset.y
            },
    )
}

/** 图片整张放进 frame 时显示出来的大小；还不知道图片多大时按占满 frame 算 */
private fun fitted(natural: Size, frame: Size): Size {
    if (natural.isUnspecified || natural.width <= 0f || natural.height <= 0f) return frame
    val factor = minOf(frame.width / natural.width, frame.height / natural.height)
    return Size(natural.width * factor, natural.height * factor)
}

/** 显示成 shown 大小的图放大 zoom 倍后，横竖各最多能挪多远：超出 frame 的部分的一半，没超出的方向是 0 */
private fun reach(shown: Size, frame: Size, zoom: Float): Offset =
    Offset(maxOf(0f, (shown.width * zoom - frame.width) / 2), maxOf(0f, (shown.height * zoom - frame.height) / 2))

/** 看一组图时顶上的一栏：左边返回箭头，第几张、一共几张，后面还在取图时转圈。后面一道渐淡的暗色，压在浅色的图上也看得清 */
@Composable
private fun ViewerBar(position: Int, count: Int, loadingMore: Boolean, onBack: () -> Unit, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    val color = scheme.contentOnDark
    Row(
        modifier
            .fillMaxWidth()
            .background(Brush.verticalGradient(scheme.viewerBarShade))
            .statusBarsPadding()
            .padding(start = 4.dp, top = 4.dp, bottom = BAR_SHADE_TAIL),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalContentColor provides color) { BackButton(onBack, contentDescription = "关闭") }
        Text("$position / $count", style = MaterialTheme.typography.bodyLarge, color = color)
        if (loadingMore) ArcSpinner(BAR_SPINNER, color, Modifier.padding(start = 10.dp))
    }
}
