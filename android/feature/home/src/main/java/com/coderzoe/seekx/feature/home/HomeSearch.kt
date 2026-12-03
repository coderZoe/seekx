package com.coderzoe.seekx.feature.home

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.core.PostSummary
import com.coderzoe.seekx.data.PostFilter
import com.coderzoe.seekx.data.Records
import com.coderzoe.seekx.data.SearchEntry
import com.coderzoe.seekx.data.SearchScope
import com.coderzoe.seekx.data.Visit
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.MemberResults
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainPress
import com.coderzoe.seekx.ui.PopupMenu
import com.coderzoe.seekx.ui.PopupMenuBack
import com.coderzoe.seekx.ui.PopupMenuItem
import com.coderzoe.seekx.ui.SearchField
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.fill

/** 搜索层出现和收起时淡入淡出多久 */
private const val FADE_MS = 200

private val HISTORY_CHIP_HEIGHT = 34.dp
private val TRASH_ICON = 20.dp

/** 垃圾桶按钮比图标大出来的一边，往右挪这么多，图标和下面的条目右边对齐 */
private val TRASH_OVERHANG = 14.dp

/**
 * 首页搜索：用页面底色盖住整个首页的一层，出现和收起时淡入淡出，下面的首页点不到。上面是返回和搜索框，框左边选搜什么（先分帖子和用户，帖子再分分区）；
 * 下面打字时是搜索历史，搜出来以后是帖子（filter、marked、onBlock 和首页列表一样）或人。收起后回到刚打开时的样子
 */
@Composable
internal fun HomeSearch(
    vm: SearchViewModel,
    visible: Boolean,
    categories: List<Category>,
    searchable: List<Category>,
    history: List<SearchEntry>,
    filter: PostFilter,
    marked: Records<Long, Visit>,
    toasts: ToastState,
    onOpenPost: (PostSummary) -> Unit,
    onBlock: (PostSummary) -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    onClose: () -> Unit,
) {
    val shownState = remember { MutableTransitionState(visible) }
    shownState.targetState = visible
    LaunchedEffect(shownState.isIdle, shownState.currentState) { if (shownState.isIdle && !shownState.currentState) vm.reset() }

    AnimatedVisibility(shownState, enter = fadeIn(tween(FADE_MS)), exit = fadeOut(tween(FADE_MS))) {
        val focusManager = LocalFocusManager.current
        val shown = vm.shown

        fun close() {
            focusManager.clearFocus()
            onClose()
        }

        fun back() {
            when {
                vm.editingHistory -> vm.editingHistory = false
                shown != null -> vm.backToTyping()
                else -> close()
            }
        }

        BackHandler(enabled = visible, onBack = ::back)
        LaunchedEffect(shown) { if (shown != null) focusManager.clearFocus() }

        Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).pointerInput(Unit) { detectTapGestures {} }) {
            Column(Modifier.fillMaxSize()) {
                TopBar(
                    title = {
                        SearchField(
                            query = vm.input,
                            onQueryChange = vm::edit,
                            placeholder = "搜索",
                            modifier = Modifier.onFocusChanged { if (it.isFocused && vm.shown != null) vm.backToTyping() },
                            focus = shown == null,
                            leading = { ScopeSwitch(vm.scope, categories, searchable, keepKeyboard = shown == null, onChoose = vm::choose) },
                            onSearch = vm::submit,
                        )
                    },
                    navigation = { BackButton(::back, contentDescription = "退出搜索") },
                    centered = false,
                    color = Color.Transparent,
                )
                val below = Modifier.weight(1f).fillMaxWidth()
                when (shown?.scope) {
                    null -> SearchHistoryPanel(history, categories, vm.editingHistory, vm::pick, vm::removeHistory, { vm.editingHistory = it }, vm::clearHistory, below)
                    is SearchScope.Posts -> Box(below.navigationBarsPadding()) {
                        PostList(
                            posts = vm.posts,
                            rotating = emptyList(),
                            filter = filter,
                            listState = rememberPostListState(shown),
                            marked = marked,
                            onOpenPost = onOpenPost,
                            onBlock = onBlock,
                            highlight = shown?.query,
                        )
                    }
                    SearchScope.Users -> MemberResults(vm.members, vm.membersLoading, vm.membersError, vm::retryMembers, onOpenProfile, below)
                }
            }
            ToastHost(toasts, Modifier.align(Alignment.BottomCenter).navigationBarsPadding())
        }
    }
}

/** 搜什么在框左边和搜索历史里的叫法，和网页搜索框一样：全部、分区名、用户；分区不认识时叫"帖子" */
private fun SearchScope.label(categories: List<Category>): String = when (this) {
    SearchScope.Users -> "用户"
    is SearchScope.Posts -> category?.let { key -> categories.firstOrNull { it.key == key }?.name ?: "帖子" } ?: "全部"
}

/** 框左边的种类按钮和后面的竖线：点开菜单先选帖子或用户，帖子后面有箭头，点进去换成分区那一级（searchable 里的分区） */
@Composable
private fun ScopeSwitch(scope: SearchScope, categories: List<Category>, searchable: List<Category>, keepKeyboard: Boolean, onChoose: (SearchScope) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    var open by remember { mutableStateOf(false) }
    var inPosts by remember { mutableStateOf(false) }

    fun pick(next: SearchScope) {
        open = false
        onChoose(next)
    }

    Row(verticalAlignment = Alignment.CenterVertically) {
        Box {
            Row(
                Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .clickable(interactionSource = null, indication = PlainPress) {
                        inPosts = false
                        open = true
                    }
                    .padding(vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(scope.label(categories), style = MaterialTheme.typography.bodyLarge, color = scheme.onSurface, maxLines = 1)
                Icon(Icons.Filled.ArrowDropDown, contentDescription = "选择搜什么", tint = scheme.onSurfaceVariant)
            }
            PopupMenu(expanded = open, onDismiss = { open = false }, keepKeyboard = keepKeyboard) {
                if (!inPosts) {
                    PopupMenuItem("帖子", onClick = { inPosts = true }, checked = scope is SearchScope.Posts, opensLevel = true)
                    PopupMenuItem("用户", onClick = { pick(SearchScope.Users) }, checked = scope == SearchScope.Users)
                } else {
                    PopupMenuBack("帖子") { inPosts = false }
                    PopupMenuItem("全部", onClick = { pick(SearchScope.Posts()) }, checked = scope == SearchScope.Posts())
                    searchable.forEach { category ->
                        PopupMenuItem(category.name, onClick = { pick(SearchScope.Posts(category.key)) }, checked = scope == SearchScope.Posts(category.key))
                    }
                }
            }
        }
        Box(Modifier.padding(start = 6.dp).width(1.dp).height(18.dp).background(scheme.outlineVariant))
    }
}

/**
 * 搜索历史，没有时整块不显示：标题右边平时是细线垃圾桶，点了进入删除状态，每条带 ×、点条目不搜，标题右边换成"全部删除 | 完成"，
 * 全部删除先问一句；删光了自己退出删除状态
 */
@Composable
private fun SearchHistoryPanel(
    entries: List<SearchEntry>,
    categories: List<Category>,
    editing: Boolean,
    onPick: (SearchEntry) -> Unit,
    onRemove: (SearchEntry) -> Unit,
    onEdit: (Boolean) -> Unit,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val scheme = MaterialTheme.colorScheme
    var confirming by remember { mutableStateOf(false) }
    LaunchedEffect(entries.isEmpty()) { if (entries.isEmpty()) onEdit(false) }
    if (entries.isEmpty()) return

    Column(modifier.padding(horizontal = 16.dp)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("搜索历史", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant, modifier = Modifier.weight(1f))
            if (editing) {
                Row(Modifier.offset(x = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    HeaderAction("全部删除") { confirming = true }
                    Box(Modifier.width(1.dp).height(14.dp).background(scheme.outlineVariant))
                    HeaderAction("完成") { onEdit(false) }
                }
            } else {
                PlainIconButton(onClick = { onEdit(true) }, modifier = Modifier.offset(x = TRASH_OVERHANG)) {
                    Icon(painterResource(R.drawable.ic_trash_line), contentDescription = "删除搜索历史", tint = scheme.outline, modifier = Modifier.size(TRASH_ICON))
                }
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            entries.forEach { entry -> HistoryChip(entry, entry.scope.label(categories), editing, { onPick(entry) }, { onRemove(entry) }) }
        }
    }
    if (confirming) {
        Alert(
            onDismiss = { confirming = false },
            title = "删除全部搜索历史？",
            actions = listOf(DialogAction("取消") {}, DialogAction("删除", destructive = true, onClick = onClear)),
        )
    }
}

/** 搜索历史标题右边删除状态时的一个字按钮 */
@Composable
private fun HeaderAction(text: String, onClick: () -> Unit) {
    Text(
        text,
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.clickable(interactionSource = null, indication = PlainPress, onClick = onClick).padding(horizontal = 6.dp, vertical = 10.dp),
    )
}

/** 搜索历史里的一条：搜的词，后面小字是当时搜的种类；删除状态时最后一个 ×，点 × 删掉，点别处不搜 */
@Composable
private fun HistoryChip(entry: SearchEntry, label: String, editing: Boolean, onPick: () -> Unit, onRemove: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val chip = Modifier.heightIn(min = HISTORY_CHIP_HEIGHT).clip(CircleShape).background(scheme.fill)
    Row(
        (if (editing) chip else chip.clickable(interactionSource = null, indication = ButtonPress, onClick = onPick))
            .padding(start = 13.dp, end = if (editing) 2.dp else 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(entry.query, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
        Spacer(Modifier.width(6.dp))
        Text(label, style = MaterialTheme.typography.labelSmall, color = scheme.onSurfaceVariant, maxLines = 1)
        if (editing) {
            Box(
                Modifier.size(30.dp).clip(CircleShape).clickable(interactionSource = null, indication = PlainPress, onClick = onRemove),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Filled.Close, contentDescription = "删除", tint = scheme.onSurfaceVariant, modifier = Modifier.size(16.dp))
            }
        }
    }
}
