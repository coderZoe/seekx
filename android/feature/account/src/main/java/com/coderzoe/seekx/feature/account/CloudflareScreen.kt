package com.coderzoe.seekx.feature.account

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.CloudflareChoice
import com.coderzoe.seekx.data.CloudflareNode
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.NodeScan
import com.coderzoe.seekx.data.StepResult
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.RisingLayer
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.SwipeAction
import com.coderzoe.seekx.ui.SwipeGroup
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTile
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.groupedCard
import com.coderzoe.seekx.ui.rememberSwipeGroup
import com.coderzoe.seekx.ui.swipeGroup
import kotlinx.coroutines.launch

/** 第一张卡离标题栏多远，和 Telegram、邮箱这些设置页一样 */
private val TOP_GAP = 12.dp
private val SPINNER_SIZE = 18.dp

/** 左滑露出的"删除"有多宽，和浏览历史一样 */
private val DELETE_WIDTH = 84.dp

/** 多选时行前面的圆圈和地址隔多远 */
private val PICK_GAP = 16.dp

/**
 * 直连用的 Cloudflare 节点：自动优选（默认，用测速最快的那个），或者点列表里测得通的一个固定用它。
 * 节点列表固定，进来时还没测过就测一次，测速时每行原地转圈、测完一行出一行；"寻找更快的地址"在这台手机的网络上找比现有的快的加到最后，"添加地址"自己加。
 * 删除照浏览历史：左滑删一个，"节点"右边的"选择"进多选一次删几个，删完能撤销；只剩一个、或者全选上时不能删
 */
@Composable
fun CloudflareScreen(forum: Forum, onBack: () -> Unit) {
    val nodes = forum.network.nodes
    val choice by nodes.choice.collectAsStateWithLifecycle()
    val auto by nodes.auto.collectAsStateWithLifecycle()
    val list by nodes.list.collectAsStateWithLifecycle()
    val measuring by nodes.measuring.collectAsStateWithLifecycle()
    val scan by nodes.scan.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()
    val swipes = rememberSwipeGroup(scroll)
    val toasts = remember { ToastState() }
    val scope = rememberCoroutineScope()
    var adding by rememberSaveable { mutableStateOf(false) }
    var picking by rememberSaveable { mutableStateOf(false) }
    var picked by rememberSaveable(stateSaver = pickedSaver()) { mutableStateOf(emptySet<String>()) }
    val addresses = list.map { it.address }
    val pickedCount = picked.count { it in addresses }
    val busy = measuring || scan != null

    fun stopPicking() {
        picking = false
        picked = emptySet()
    }

    fun remove(targets: Set<String>) {
        val removal = nodes.remove(targets) ?: return
        val text = if (removal.count == 1) "已删除这个地址" else "已删除 ${removal.count} 个地址"
        toasts.show(Toast.done(text) { nodes.restore(removal) })
    }

    fun findFaster() {
        scope.launch {
            val added = nodes.findFaster() ?: return@launch
            toasts.show(if (added > 0) Toast.done("加了 $added 个更快的地址") else Toast.hint("没找到比现在更快的地址"))
        }
    }

    BackHandler(enabled = picking, onBack = ::stopPicking)
    LaunchedEffect(Unit) { if (list.none { it.measuring || it.result != null }) nodes.measureAll() }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("Cloudflare 地址") },
                navigation = { BackButton({ if (picking) stopPicking() else onBack() }) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        bottomBar = {
            RisingLayer(visible = picking) {
                NodesPickBar(
                    pickedCount = pickedCount,
                    total = addresses.size,
                    onToggleAll = { picked = if (pickedCount == addresses.size) emptySet() else addresses.toSet() },
                    onDelete = {
                        remove(picked)
                        stopPicking()
                    },
                )
            }
        },
        snackbarHost = { ToastHost(toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().verticalScroll(scroll).swipeGroup(swipes),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(TOP_GAP))
            AutoCard(chosen = choice == CloudflareChoice.Auto, current = auto) { nodes.choose(CloudflareChoice.Auto) }
            GroupTitle("节点", action = if (picking) "完成" else "选择", onAction = { if (picking) stopPicking() else picking = true })
            NodesCard(
                list = list,
                fixed = choice.address,
                picking = picking,
                picked = picked,
                swipes = swipes,
                measuring = measuring,
                scanning = scan != null,
                onPick = { picked = picked.toggled(it) },
                onChoose = { nodes.choose(CloudflareChoice.Fixed(it)) },
                onRemove = { remove(setOf(it)) },
                onMeasure = nodes::measureAll,
            )
            if (!picking) {
                Spacer(Modifier.height(GROUP_CARD_GAP))
                MoreCard(scan, enabled = !busy, onFindFaster = ::findFaster, onAdd = { adding = true })
            }
        }
    }

    if (adding) {
        AddAddress(onDismiss = { adding = false }, onSubmit = nodes::add)
    }
}

/** 自动优选那张卡：写着现在用的是哪个，选着自动优选时打勾，点了换回自动优选 */
@Composable
private fun AutoCard(chosen: Boolean, current: String, onChoose: () -> Unit) {
    GroupCard {
        SettingRow("自动优选", Modifier.clickable(onClick = onChoose), subtitle = "当前：$current") {
            if (chosen) Chosen()
        }
    }
}

/**
 * 节点那张卡：每个节点一行，fixed 是固定用的那个。点一行固定用它（测通了的才行），多选时点一行选上或取消；
 * 不在多选时最后一行是重新测速，正在测速或者正在找更快的地址时点不了
 */
@Composable
private fun NodesCard(
    list: List<CloudflareNode>,
    fixed: String?,
    picking: Boolean,
    picked: Set<String>,
    swipes: SwipeGroup,
    measuring: Boolean,
    scanning: Boolean,
    onPick: (String) -> Unit,
    onChoose: (String) -> Unit,
    onRemove: (String) -> Unit,
    onMeasure: () -> Unit,
) {
    GroupCard(Modifier.padding(bottom = if (picking) 16.dp else 0.dp)) {
        list.forEachIndexed { index, node ->
            if (index > 0) SettingDivider()
            key(node.address) {
                NodeRow(
                    node,
                    chosen = node.address == fixed,
                    removable = list.size > 1,
                    picking = picking,
                    picked = node.address in picked,
                    group = swipes,
                    onClick = {
                        when {
                            picking -> onPick(node.address)
                            node.ms != null -> onChoose(node.address)
                        }
                    },
                    onRemove = { onRemove(node.address) },
                )
            }
        }
        if (!picking) {
            SettingDivider()
            ActionRow(
                text = if (measuring && !scanning) "正在测速…" else "重新测速",
                color = MaterialTheme.colorScheme.primary,
                enabled = !measuring && !scanning,
                onClick = onMeasure,
            )
        }
    }
}

/**
 * 节点的一行：地址，右边正在测时转圈，测完写用时，不能用时写卡在哪，固定用的打勾；能删时左滑露出删除。
 * 多选时前面是选中用的圆圈，不能左滑
 */
@Composable
private fun NodeRow(
    node: CloudflareNode,
    chosen: Boolean,
    removable: Boolean,
    picking: Boolean,
    picked: Boolean,
    group: SwipeGroup,
    onClick: () -> Unit,
    onRemove: () -> Unit,
) {
    val scheme = MaterialTheme.colorScheme
    SwipeAction(
        label = "删除",
        color = scheme.destructiveTile,
        contentColor = scheme.destructive,
        width = DELETE_WIDTH,
        shape = RectangleShape,
        onAction = onRemove,
        onClick = onClick,
        group = group,
        enabled = removable && !picking,
    ) {
        Row(Modifier.background(scheme.groupedCard), verticalAlignment = Alignment.CenterVertically) {
            AnimatedVisibility(picking) { PickMark(picked, Modifier.padding(start = PICK_GAP)) }
            SettingRow(node.address, Modifier.weight(1f)) {
                val result = node.result
                val ms = node.ms
                when {
                    node.measuring -> ArcSpinner(SPINNER_SIZE, scheme.primary)
                    result is StepResult.Failed -> Text(result.summary, style = MaterialTheme.typography.bodyMedium, color = scheme.destructive)
                    ms != null -> Text("$ms ms", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
                }
                if (chosen && !picking) Chosen()
            }
        }
    }
}

/** 最下面那张卡：寻找更快的地址、添加地址 */
@Composable
private fun MoreCard(scan: NodeScan?, enabled: Boolean, onFindFaster: () -> Unit, onAdd: () -> Unit) {
    GroupCard(Modifier.padding(bottom = 16.dp)) {
        ScanRow(scan, enabled = enabled, onClick = onFindFaster)
        SettingDivider()
        ValueRow("添加地址", null, onClick = onAdd)
    }
}

/** "寻找更快的地址"：主题色的字，点了开始找；正在找时前面转圈、右边写测到第几个，测速或正在找时点不了 */
@Composable
private fun ScanRow(scan: NodeScan?, enabled: Boolean, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    CompositionLocalProvider(LocalContentColor provides if (enabled) scheme.primary else scheme.outline) {
        SettingRow(
            if (scan != null) "正在寻找更快的地址" else "寻找更快的地址",
            Modifier.clickable(enabled = enabled, onClick = onClick),
            icon = scan?.let { { ArcSpinner(SPINNER_SIZE, scheme.primary) } },
        ) {
            if (scan != null) Text("${scan.done} / ${scan.total}", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
        }
    }
}

/** 多选时底部那一栏：全选和删除。全选上时不能删（至少留一个地址），按钮上写明 */
@Composable
private fun NodesPickBar(pickedCount: Int, total: Int, onToggleAll: () -> Unit, onDelete: () -> Unit) {
    val all = pickedCount == total
    PickBar(
        all = all,
        deleteText = when {
            all -> "至少留一个"
            pickedCount > 0 -> "删除 $pickedCount 个"
            else -> "删除"
        },
        deletable = pickedCount > 0 && !all,
        onToggleAll = onToggleAll,
        onDelete = onDelete,
    )
}

/** 添加一个节点地址：打开就能输入；没加进去时留着框、写明原因 */
@Composable
private fun AddAddress(onDismiss: () -> Unit, onSubmit: (String) -> String?) {
    val field = rememberTextFieldState()
    val focus = remember { FocusRequester() }
    var problem by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(focus) { focus.requestFocus() }
    Alert(
        onDismiss = onDismiss,
        title = "添加地址",
        actions = listOf(
            DialogAction("取消") {},
            DialogAction("添加", closes = false) {
                problem = onSubmit(field.text.toString())
                if (problem == null) onDismiss()
            },
        ),
    ) {
        FormField(field, Modifier.focusRequester(focus), placeholder = "IPv4 地址", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri))
        problem?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.destructive) }
    }
}
