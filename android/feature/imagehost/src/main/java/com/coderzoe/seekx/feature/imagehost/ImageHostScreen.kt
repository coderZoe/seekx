package com.coderzoe.seekx.feature.imagehost

import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import coil3.compose.AsyncImage
import com.coderzoe.seekx.core.HostedImage
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.ImageHost
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.ImageAuthDialog
import com.coderzoe.seekx.editor.ImageHostAuth
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.ImageViewer
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.ProgressNote
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.gridDragSelect
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.rememberHaptics
import com.coderzoe.seekx.ui.softFill
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** 缩略图格子最窄多宽，一行能放几个就放几个 */
private val TILE_MIN_WIDTH = 110.dp
private val TILE_GAP = 3.dp
private val CHECK_SIZE = 22.dp

/** 复制到剪贴板时这条内容的说明 */
private const val CLIP_LABEL = "图片链接"

/** 图床管理：NodeImage 上传过的图按图床给的顺序排成缩略图格子，右上角上传和"选择"；点一张看大图，长按大图能复制链接、删除；长按格子里的一张进入选择并选中它；选择时点一张选一张，横着滑或长按后滑连着选（[gridDragSelect]），选中或取消一张轻震一下，下面是全选、复制链接、删除，按返回退出选择。没授权时先授权 */
@Composable
fun ImageHostScreen(forum: Forum, onBack: () -> Unit) {
    val vm: ImageHostViewModel = viewModel { ImageHostViewModel(forum.images, forum.actionScope) }
    val copy = rememberCopyText(vm.toasts::show)
    val authorized by vm.auth.authorized.collectAsStateWithLifecycle()
    val images = vm.images
    var asking by rememberSaveable { mutableStateOf(false) }
    var viewing by rememberSaveable { mutableStateOf<Int?>(null) }
    var confirming by remember { mutableStateOf<List<HostedImage>?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { uris -> vm.upload(uris) }
    val grid = rememberLazyGridState()

    val selected = vm.selected
    BackHandler(enabled = selected != null, onBack = vm::endSelecting)
    Scaffold(
        topBar = {
            val lined = grid.canScrollBackward
            if (selected != null) {
                SelectingBar(selected.size, lined, onEnd = vm::endSelecting)
            } else {
                HostBar(
                    authorized = authorized,
                    canUpload = !vm.uploading.running,
                    canSelect = !images.isNullOrEmpty(),
                    lined = lined,
                    onBack = onBack,
                    onUpload = { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
                    onSelect = vm::startSelecting,
                )
            }
        },
        bottomBar = {
            if (selected != null && images != null) {
                SelectionBar(
                    allSelected = selected.size == images.size,
                    count = selected.size,
                    onSelectAll = vm::toggleAll,
                    onCopy = { copy(CLIP_LABEL, images.filter { it.id in selected }.joinToString("\n") { it.url }) },
                    onDelete = { confirming = images.filter { it.id in selected } },
                )
            }
        },
        snackbarHost = { ToastHost(vm.toasts) },
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            val failure = vm.failure
            when {
                !authorized -> ListNote("还没有授权 NodeImage 图床", Modifier.padding(top = 32.dp), action = "授权") { asking = true }
                images == null && failure != null -> ListNote(failure, Modifier.padding(top = 32.dp), action = "重试", onAction = vm::load)
                images == null -> ListLoading(Modifier.padding(top = 24.dp))
                images.isEmpty() -> ListNote("还没有图片", Modifier.padding(top = 32.dp))
                else -> ImageGrid(
                    images = images,
                    state = grid,
                    selected = selected,
                    selection = { vm.selected },
                    uploading = vm.uploading.running,
                    onToggle = vm::toggle,
                    onSelect = vm::select,
                    onView = { viewing = it },
                )
            }
        }
    }

    viewing?.let { start ->
        images?.takeIf { start in it.indices }?.let { shown ->
            ImageViewer(
                urls = shown.map { it.url },
                start = start,
                onDismiss = { viewing = null },
                copyable = true,
                onDelete = { index ->
                    viewing = null
                    confirming = listOf(shown[index])
                },
            )
        }
    }

    confirming?.let { doomed ->
        ActionSheet(
            title = null,
            message = "确定要删除 ${doomed.size} 张图片吗？此操作不可撤销。",
            onDismiss = { confirming = null },
            actions = listOf(DialogAction("删除", destructive = true) { vm.delete(doomed.map { it.id }) }),
        )
    }

    if (asking) ImageAuthDialog(vm.auth, onClose = { asking = false })
}

/** 选择时的顶栏：已选几张，左边的叉和右边的完成都退出选择 */
@Composable
private fun SelectingBar(count: Int, lined: Boolean, onEnd: () -> Unit) {
    TopBar(
        title = { Text("已选 $count 张") },
        navigation = { PlainIconButton(onClick = onEnd) { Icon(Icons.Filled.Close, contentDescription = "退出选择") } },
        actions = { PlainTextButton("完成", onEnd) },
        lined = lined,
    )
}

/** 平时的顶栏：授权了才有上传（正在上传时点不了）和选择（没有图时点不了） */
@Composable
private fun HostBar(
    authorized: Boolean,
    canUpload: Boolean,
    canSelect: Boolean,
    lined: Boolean,
    onBack: () -> Unit,
    onUpload: () -> Unit,
    onSelect: () -> Unit,
) {
    TopBar(
        title = { Text("图床管理") },
        navigation = { BackButton(onBack) },
        actions = {
            if (authorized) {
                PlainIconButton(onClick = onUpload, enabled = canUpload) {
                    Icon(painterResource(R.drawable.ic_add_photo), contentDescription = "上传图片")
                }
                PlainTextButton("选择", onSelect, enabled = canSelect)
            }
        },
        lined = lined,
    )
}

/**
 * 缩略图格子，最后一行写共几张，正在上传时写正在上传。selected 不为 null 时在选择：点一张选上或取消，横着滑或长按后滑连着选
 * （selection 取拖动时选着的，onSelect 给拖完的一整组）；不在选择时点一张看大图，onView 给它的位置
 */
@Composable
private fun ImageGrid(
    images: List<HostedImage>,
    state: LazyGridState,
    selected: Set<String>?,
    selection: () -> Set<String>?,
    uploading: Boolean,
    onToggle: (String) -> Unit,
    onSelect: (Set<String>) -> Unit,
    onView: (Int) -> Unit,
) {
    val haptics = rememberHaptics()
    val ids = remember(images) { images.map { it.id } }
    LazyVerticalGrid(
        columns = GridCells.Adaptive(TILE_MIN_WIDTH),
        state = state,
        modifier = Modifier.fillMaxSize().gridDragSelect(state, ids, selection, haptics, onSelect),
        horizontalArrangement = Arrangement.spacedBy(TILE_GAP),
        verticalArrangement = Arrangement.spacedBy(TILE_GAP),
        contentPadding = PaddingValues(bottom = 16.dp),
    ) {
        itemsIndexed(images, key = { _, image -> image.id }) { index, image ->
            Thumbnail(image, selected = selected?.let { image.id in it }) {
                if (selected != null) {
                    haptics.selectionChanged()
                    onToggle(image.id)
                } else {
                    onView(index)
                }
            }
        }
        item(span = { GridItemSpan(maxLineSpan) }) {
            Box(Modifier.fillMaxWidth().padding(top = 12.dp), contentAlignment = Alignment.Center) {
                if (uploading) ProgressNote("正在上传…") else ListNote("共 ${images.size} 张")
            }
        }
    }
}

/** 一格缩略图，加载不出缩略图时换原图；selected 不为 null 时在选择，右上角画圆圈，选中的打勾 */
@Composable
private fun Thumbnail(image: HostedImage, selected: Boolean?, onClick: () -> Unit) {
    var fallback by remember(image.id) { mutableStateOf(false) }
    Box(Modifier.aspectRatio(1f).background(MaterialTheme.colorScheme.softFill).clickable(onClick = onClick)) {
        AsyncImage(
            model = if (fallback) image.url else image.thumbnail,
            contentDescription = image.filename,
            contentScale = ContentScale.Crop,
            onError = { fallback = true },
            modifier = Modifier.fillMaxSize(),
        )
        if (selected != null) SelectionCheck(selected, Modifier.align(Alignment.TopEnd).padding(6.dp))
    }
}

/** 选择时右上角的圆圈：选中是强调色底上的勾，没选中是白边的半透明圈 */
@Composable
private fun SelectionCheck(checked: Boolean, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    Box(
        modifier
            .size(CHECK_SIZE)
            .clip(CircleShape)
            .background(if (checked) scheme.primary else Color.Black.copy(alpha = CHECK_SHADE))
            .border(2.dp, Color.White, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        if (checked) Icon(Icons.Filled.Check, contentDescription = "已选", tint = scheme.onPrimary, modifier = Modifier.size(14.dp))
    }
}

/** 没选中的圆圈里压暗多少，让白边在浅色图片上也看得见 */
private const val CHECK_SHADE = 0.2f

/** 选择时最下面一条：全选（都选了时是取消全选）、复制链接、删除（带张数），没选中时后两个不能点 */
@Composable
private fun SelectionBar(allSelected: Boolean, count: Int, onSelectAll: () -> Unit, onCopy: () -> Unit, onDelete: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Box(Modifier.background(scheme.surface).navigationBarsPadding()) {
        HorizontalDivider(color = scheme.hairline)
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            PlainTextButton(if (allSelected) "取消全选" else "全选", onSelectAll)
            PlainTextButton("复制链接", onCopy, enabled = count > 0)
            PlainTextButton(if (count > 0) "删除 ($count)" else "删除", onDelete, color = scheme.destructive, enabled = count > 0)
        }
    }
}

/** 图床管理的数据：授权、我的图片、选择、上传和删除；当前账号授权过就取图片，授权状态变了跟着重取或清掉 */
internal class ImageHostViewModel(private val host: ImageHost, actionScope: CoroutineScope) : ViewModel() {
    val toasts = ToastState()
    val auth = ImageHostAuth(host, viewModelScope)

    /** 我的图片，按图床给的顺序，还没取到时为 null */
    var images by mutableStateOf<List<HostedImage>?>(null)
        private set

    /** 一次都没取到时给用户看的原因 */
    var failure by mutableStateOf<String?>(null)
        private set

    /** 在选择时是选中的图片编号，不在选择时为 null */
    var selected by mutableStateOf<Set<String>?>(null)
        private set

    private val loading = Work(viewModelScope, Throwable::userMessage) { if (images == null) failure = it else toasts.show(Toast.failed(it)) }
    val uploading = Work(actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }
    private val deleting = Work(actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    init {
        viewModelScope.launch {
            host.authorized.collect { authorized ->
                selected = null
                if (authorized) load() else images = null
            }
        }
    }

    fun load() {
        failure = null
        loading.restart { images = host.images() }
    }

    fun startSelecting() {
        selected = emptySet()
    }

    fun endSelecting() {
        selected = null
    }

    fun toggle(id: String) {
        selected = selected?.let { if (id in it) it - id else it + id }
    }

    /** 换成新的选中；不在选择时长按一张也会调它，这时进入选择 */
    fun select(ids: Set<String>) {
        selected = ids
    }

    /** 都选了时全部取消，否则全选 */
    fun toggleAll() {
        val all = images.orEmpty().mapTo(mutableSetOf()) { it.id }
        selected = if (selected == all) emptySet() else all
    }

    /** 一张张传上去，传完、或者有一张没传成时重新取图片，已经传上去的显示出来 */
    fun upload(uris: List<Uri>) {
        if (uris.isEmpty()) return
        uploading.start {
            try {
                uris.forEach { host.upload(it) }
                toasts.show(Toast.done("已上传"))
            } finally {
                load()
            }
        }
    }

    /** 一张张删，删掉一张就从格子和选择里去掉；全删完退出选择 */
    fun delete(ids: List<String>) {
        deleting.start {
            ids.forEach { id ->
                host.delete(id)
                images = images?.filterNot { it.id == id }
                selected = selected?.minus(id)
            }
            selected = null
            toasts.show(Toast.done("已删除"))
        }
    }
}
