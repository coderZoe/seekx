package com.coderzoe.seekx.feature.account

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.Delete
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.vectorResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.History
import com.coderzoe.seekx.data.Records
import com.coderzoe.seekx.data.Visit
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.Covered
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.ListEnd
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.PostBrief
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.RisingLayer
import com.coderzoe.seekx.ui.SearchField
import com.coderzoe.seekx.ui.StatusView
import com.coderzoe.seekx.ui.SwipeAction
import com.coderzoe.seekx.ui.SwipeGroup
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.clockTime
import com.coderzoe.seekx.ui.dayTitle
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTile
import com.coderzoe.seekx.ui.groupRowShape
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.groupedCard
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.rememberSwipeGroup
import com.coderzoe.seekx.ui.swipeGroup
import kotlinx.coroutines.flow.StateFlow

internal val VISIT_PADDING = 16.dp
private val DELETE_WIDTH = 84.dp


/** 浏览历史：看过的帖子按日子分组，一天一张卡；点一条打开帖子，左滑删除，右上角进入多选，删完能撤销 */
@Composable
fun HistoryScreen(forum: Forum, onBack: () -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val vm: HistoryViewModel = viewModel { HistoryViewModel(forum.history) }
    val visits by vm.visits.collectAsStateWithLifecycle()
    var picking by rememberSaveable { mutableStateOf(false) }
    var picked by rememberSaveable(stateSaver = pickedSaver()) { mutableStateOf(emptySet<Long>()) }
    var searching by rememberSaveable { mutableStateOf(false) }
    var query by rememberSaveable { mutableStateOf("") }
    var focusSearch by remember { mutableStateOf(false) }
    val days = remember(visits) { groupByDay(visits.all) { it.time } }
    val pickedCount = picked.count { it in visits }
    val keyword = query.trim()
    val results = remember(visits, keyword) { visits.all.filter { it.matches(keyword) } }

    fun stopPicking() {
        picking = false
        picked = emptySet()
    }

    fun open(visit: Visit) = onOpenPost(PostTarget(visit.postId, visit.title))

    fun openSearch() {
        searching = true
        focusSearch = true
    }

    fun closeSearch() {
        searching = false
        query = ""
    }

    BackHandler(enabled = picking, onBack = ::stopPicking)
    BackHandler(enabled = searching, onBack = ::closeSearch)
    val listState = rememberLazyListState()

    Scaffold(
        topBar = {
            val lined = listState.canScrollBackward
            if (searching) {
                SearchBar(query, onQuery = { query = it }, focus = focusSearch, lined = lined, onClose = ::closeSearch)
            } else {
                TitleBar(
                    picking = picking,
                    hasVisits = !visits.isEmpty(),
                    lined = lined,
                    onBack = { if (picking) stopPicking() else onBack() },
                    onSearch = ::openSearch,
                    onPick = { picking = true },
                    onDone = ::stopPicking,
                )
            }
        },
        bottomBar = {
            RisingLayer(visible = picking) {
                PickBar(
                    all = pickedCount == visits.size,
                    deleteText = if (pickedCount > 0) "删除 $pickedCount 条" else "删除",
                    deletable = pickedCount > 0,
                    onToggleAll = { picked = if (pickedCount == visits.size) emptySet() else visits.all.mapTo(HashSet()) { it.postId } },
                    onDelete = {
                        vm.delete(picked)
                        stopPicking()
                    },
                )
            }
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        if (visits.isEmpty()) {
            StatusView(ImageVector.vectorResource(R.drawable.ic_row_history), "还没有看过的帖子", Modifier.padding(padding))
            return@Scaffold
        }
        Box(Modifier.padding(padding).consumeWindowInsets(padding).fillMaxSize()) {
            Covered(active = searching, onDismiss = ::closeSearch, cover = MaterialTheme.colorScheme.groupedBackground, modifier = Modifier.fillMaxSize()) {
                VisitList(
                    listState = listState,
                    days = days,
                    picking = picking,
                    picked = picked,
                    onClick = { visit -> if (picking) picked = picked.toggled(visit.postId) else open(visit) },
                    onDelete = { visit -> vm.delete(setOf(visit.postId)) },
                )
            }
            if (searching && keyword.isNotEmpty()) {
                HistoryResults(
                    results = results,
                    query = keyword,
                    onOpen = ::open,
                    modifier = Modifier.align(Alignment.TopCenter).imePadding(),
                )
            }
        }
    }
}

/** 搜索时的顶栏：搜索框，左边收起搜索；focus 为 true 时框里弹出键盘 */
@Composable
private fun SearchBar(query: String, onQuery: (String) -> Unit, focus: Boolean, lined: Boolean, onClose: () -> Unit) {
    TopBar(
        title = { SearchField(query, onQuery, "搜索看过的帖子", focus = focus, container = MaterialTheme.colorScheme.groupedCard) },
        navigation = { BackButton(onClose, contentDescription = "收起搜索") },
        centered = false,
        lined = lined,
        color = MaterialTheme.colorScheme.groupedBackground,
    )
}

/** 平时的顶栏：标题，多选时右边是完成；不在多选、有记录时右边是搜索和删除记录（点了进多选） */
@Composable
private fun TitleBar(
    picking: Boolean,
    hasVisits: Boolean,
    lined: Boolean,
    onBack: () -> Unit,
    onSearch: () -> Unit,
    onPick: () -> Unit,
    onDone: () -> Unit,
) {
    TopBar(
        title = { Text("浏览历史") },
        navigation = { BackButton(onBack) },
        actions = {
            when {
                picking -> PlainTextButton("完成", onDone)
                hasVisits -> {
                    PlainIconButton(onClick = onSearch) { Icon(Icons.Filled.Search, contentDescription = "搜索") }
                    PlainIconButton(onClick = onPick) { Icon(Icons.Outlined.Delete, contentDescription = "删除记录") }
                }
            }
        },
        lined = lined,
        color = MaterialTheme.colorScheme.groupedBackground,
    )
}

/** 按天分组的浏览记录，一天一张卡。picking 时每行前面有选中用的圆圈，不能左滑 */
@Composable
private fun VisitList(
    listState: LazyListState,
    days: List<Day<Visit>>,
    picking: Boolean,
    picked: Set<Long>,
    onClick: (Visit) -> Unit,
    onDelete: (Visit) -> Unit,
) {
    val width = Modifier.pageWidth()
    val swipes = rememberSwipeGroup(listState)
    LazyColumn(
        Modifier.fillMaxSize().swipeGroup(swipes),
        state = listState,
        contentPadding = PaddingValues(bottom = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        days.forEach { day ->
            item(key = "title-${day.date}") { GroupTitle(day.date?.let { dayTitle(it) }.orEmpty(), Modifier.animateItem()) }
            itemsIndexed(day.items, key = { _, visit -> visit.postId }) { index, visit ->
                HistoryRow(
                    first = index == 0,
                    last = index == day.items.lastIndex,
                    group = swipes,
                    picking = picking,
                    picked = visit.postId in picked,
                    onClick = { onClick(visit) },
                    onDelete = { onDelete(visit) },
                    modifier = width.animateItem().padding(horizontal = GROUP_CARD_MARGIN),
                ) {
                    VisitRow(visit)
                }
            }
        }
        item(key = "end") { ListEnd("没有更多了", width.padding(vertical = 18.dp)) }
    }
}

/** 浏览历史页的数据和操作：当前身份看过的帖子、删掉几条和撤销 */
internal class HistoryViewModel(private val history: History) : ViewModel() {
    val visits: StateFlow<Records<Long, Visit>> = history.visits
    val toasts = ToastState()

    /** 删除这些帖子的浏览记录，提示里能撤销 */
    fun delete(postIds: Set<Long>) {
        val removed = history.remove(postIds)
        if (removed.isEmpty()) return
        val message = if (removed.size == 1) "已删除这条记录" else "已删除 ${removed.size} 条记录"
        toasts.show(Toast.done(message) { history.restore(removed) })
    }
}

/** 卡片里的一行：左滑露出删除，多选时前面是选中用的圆圈；first、last 是不是这一天的第一行、最后一行，决定圆角和顶上的细线 */
@Composable
private fun HistoryRow(
    first: Boolean,
    last: Boolean,
    group: SwipeGroup,
    picking: Boolean,
    picked: Boolean,
    onClick: () -> Unit,
    onDelete: () -> Unit,
    modifier: Modifier,
    content: @Composable () -> Unit,
) {
    val scheme = MaterialTheme.colorScheme
    SwipeAction(
        label = "删除",
        color = scheme.destructiveTile,
        contentColor = scheme.destructive,
        width = DELETE_WIDTH,
        shape = groupRowShape(first, last),
        onAction = onDelete,
        onClick = onClick,
        group = group,
        modifier = modifier,
        enabled = !picking,
    ) {
        Row(Modifier.background(scheme.groupedCard), verticalAlignment = Alignment.CenterVertically) {
            AnimatedVisibility(picking) { PickMark(picked, Modifier.padding(start = VISIT_PADDING)) }
            Column(Modifier.weight(1f)) {
                if (!first) HorizontalDivider(Modifier.padding(start = VISIT_PADDING), color = scheme.hairline)
                content()
            }
        }
    }
}

/** 一条浏览记录，time 默认是几点看的，highlight 是标成主题色的字 */
@Composable
internal fun VisitRow(visit: Visit, highlight: String = "", time: String = clockTime(visit.time)) {
    PostBrief(
        title = visit.title,
        authorUid = visit.opUid,
        authorName = visit.opName,
        category = visit.category,
        readLimit = visit.readLimit,
        time = time,
        modifier = Modifier.fillMaxWidth().padding(horizontal = VISIT_PADDING, vertical = 12.dp),
        highlight = highlight,
    )
}

