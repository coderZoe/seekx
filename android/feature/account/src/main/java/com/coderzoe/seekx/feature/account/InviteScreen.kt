package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.Balance
import com.coderzoe.seekx.core.InviteCode
import com.coderzoe.seekx.core.InvitePayment
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Invites
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.Alert
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.Bone
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupRow
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.LoadMoreWhenShown
import com.coderzoe.seekx.ui.PagedList
import com.coderzoe.seekx.ui.PagingStatus
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.SplitRow
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagBone
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.accentTile
import com.coderzoe.seekx.ui.available
import com.coderzoe.seekx.ui.clockTime
import com.coderzoe.seekx.ui.dayTitle
import com.coderzoe.seekx.ui.fill
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.localDay
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.pagedItems
import com.coderzoe.seekx.ui.rememberCopyText
import kotlinx.coroutines.CoroutineScope

private val ROW_PADDING = 16.dp
private val ROW_HEIGHT = 60.dp

/** 购买按钮的占位有多宽，高度和按钮一样，占的地方也和按钮一样（按钮四周留够手指点的地方） */
private val BUTTON_BONE_WIDTH = 56.dp

/** 还没取到时，购买和邀请码各画几行占位 */
private const val BONE_ROWS = 2

/** 邀请好友，照网页的邀请页：上面用鸡腿或星辰买邀请码，下面是我的邀请码，没用过的点了复制 */
@Composable
fun InviteScreen(forum: Forum, onBack: () -> Unit) {
    val vm: InviteViewModel = viewModel { InviteViewModel(forum.invites, forum.actionScope) }
    val balance by forum.wallet.balance.collectAsStateWithLifecycle()
    val copy = rememberCopyText(vm.toasts::show)
    var confirming by rememberSaveable { mutableStateOf<InvitePayment?>(null) }
    val state = rememberLazyListState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("邀请好友") },
                navigation = { BackButton(onBack) },
                lined = state.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        RefreshBox(refreshing = vm.refreshing, onRefresh = vm::refresh, modifier = Modifier.padding(padding).fillMaxSize()) {
            LazyColumn(
                Modifier.fillMaxSize(),
                state = state,
                contentPadding = PaddingValues(bottom = 16.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                purchase(vm.prices, vm.pricesError, vm.buying, balance, onRetry = vm::loadPrices, onBuy = { confirming = it })
                codeList(vm.codes) { code -> copy("邀请码", code.code) }
            }
        }
    }

    val payment = confirming
    val cost = payment?.let { vm.prices?.get(it) }
    val have = payment?.let { balance?.get(it) }
    if (payment != null && cost != null && have != null) {
        Alert(
            onDismiss = { confirming = null },
            title = "买一个邀请码？",
            message = "花 $cost 个${payment.unit}，买完剩 ${have - cost} 个。买了不能退回。",
            actions = listOf(
                DialogAction("取消") {},
                DialogAction("购买") { vm.buy(payment) },
            ),
        )
    }
}

/** 邀请页的数据：价格和我的邀请码，下拉时都重新取，买完不管成没成都重新取邀请码 */
internal class InviteViewModel(private val invites: Invites, actionScope: CoroutineScope) : ViewModel() {
    val toasts = ToastState()

    /** 每种付法要多少，还没取到时为 null */
    var prices by mutableStateOf<Map<InvitePayment, Int>?>(null)
        private set

    /** 一次都没取到价格时的原因 */
    var pricesError by mutableStateOf<String?>(null)
        private set

    /** 正在买的那一种，没在买时为 null */
    var buying by mutableStateOf<InvitePayment?>(null)
        private set

    val codes = PagedList(viewModelScope, Throwable::userMessage, InviteCode::code, invites::codes)

    private val pricesLoading = Work(viewModelScope, Throwable::userMessage, ::onPricesError)
    private val purchase = Work(actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }
    private var pulled by mutableStateOf(false)

    val refreshing: Boolean get() = codes.refreshing || (pulled && pricesLoading.running)

    init {
        loadPrices()
        codes.loadMore()
    }

    fun loadPrices() {
        pulled = false
        fetchPrices()
    }

    fun refresh() {
        pulled = true
        fetchPrices()
        codes.refresh(toasts)
    }

    fun buy(payment: InvitePayment) {
        if (buying != null) return
        buying = payment
        purchase.start {
            try {
                invites.buy(payment)
                toasts.show(Toast.done("购买成功"))
            } finally {
                buying = null
                codes.reload()
            }
        }
    }

    private fun fetchPrices() {
        pricesError = null
        pricesLoading.restart { prices = invites.prices() }
    }

    /** 已经有价格时（下拉重新取失败）留着原来的，只提示一次 */
    private fun onPricesError(message: String) {
        if (prices == null) pricesError = message else toasts.show(Toast.failed(message))
    }
}

/** 买一个邀请码：取到价格和余额前是占位，价格一次都没取到时写原因和重试；站点一种都没开放时整块不显示 */
private fun LazyListScope.purchase(
    prices: Map<InvitePayment, Int>?,
    error: String?,
    buying: InvitePayment?,
    balance: Balance?,
    onRetry: () -> Unit,
    onBuy: (InvitePayment) -> Unit,
) {
    if (prices?.isEmpty() == true) return
    val width = Modifier.pageWidth()
    item(key = "buy-title") { GroupTitle("买一个邀请码") }
    item(key = "buy") {
        when {
            prices != null && balance != null -> GroupCard {
                prices.entries.forEachIndexed { index, (payment, cost) ->
                    if (index > 0) SettingDivider()
                    BuyRow(payment, cost, balance[payment], buying, onBuy)
                }
            }
            error != null -> ListNote(error, width.padding(vertical = 12.dp), action = "重试", onAction = onRetry)
            else -> Skeleton { GroupCard { Rows(BONE_ROWS) { BuyBone() } } }
        }
    }
}

/** 我的邀请码：第一页没到时是占位，没有时写一句，有时一个码一行，最后是加载中、出错或到底了 */
private fun LazyListScope.codeList(codes: PagedList<InviteCode, Int>, onCopy: (InviteCode) -> Unit) {
    val width = Modifier.pageWidth()
    item(key = "codes-title") { GroupTitle("我的邀请码") }
    when {
        codes.waitingFirst -> item(key = "codes-bones") {
            LoadMoreWhenShown(codes)
            Skeleton { GroupCard { Rows(BONE_ROWS) { CodeBone() } } }
        }
        codes.items.isEmpty() -> item(key = "codes-empty") {
            val error = codes.error
            if (error != null) {
                ListNote(error, width.padding(vertical = 12.dp), action = "重试", onAction = codes::loadMore)
            } else {
                GroupCard {
                    Text(
                        text = "还没有邀请码",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = ROW_PADDING, vertical = 22.dp),
                    )
                }
            }
        }
        else -> {
            pagedItems(codes, codes.items, key = InviteCode::code) { index, code ->
                CodeRow(code, first = index == 0, last = index == codes.items.lastIndex, onCopy = onCopy)
            }
            item(key = "codes-footer") { PagingStatus(codes, width.padding(vertical = 12.dp)) }
        }
    }
}

/** 一种付法：花多少、我有多少（不够时写还差多少），右边是购买按钮。不够时、正在买的时候按钮不能再点，正在买的那个按钮里转圈 */
@Composable
private fun BuyRow(payment: InvitePayment, cost: Int, have: Int, buying: InvitePayment?, onBuy: (InvitePayment) -> Unit) {
    val short = cost - have
    val busy = buying == payment
    val buyingOther = buying != null && !busy
    InviteRow(
        leading = {
            Column {
                Text("用 $cost 个${payment.unit}", style = MaterialTheme.typography.bodyLarge)
                Caption(if (short > 0) "我有 $have 个，还差 $short 个" else "我有 $have 个")
            }
        },
        trailing = {
            CapsuleButton("购买", { onBuy(payment) }, size = ButtonSize.Small, enabled = short <= 0 && !buyingOther, busy = busy)
        },
    )
}

/** 一个邀请码：码和创建时间，右边写能不能用。没用过的整行能点，点了复制 */
@Composable
private fun CodeRow(code: InviteCode, first: Boolean, last: Boolean, onCopy: (InviteCode) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    GroupRow(first, last, onClickLabel = "复制", onClick = if (code.used) null else ({ onCopy(code) })) {
        InviteRow(
            leading = {
                Column {
                    Text(
                        text = code.code,
                        style = MaterialTheme.typography.bodyLarge,
                        fontFamily = FontFamily.Monospace,
                        color = if (code.used) scheme.outline else scheme.onSurface,
                    )
                    code.created?.let { Caption("${dayTitle(localDay(it))} ${clockTime(it)} 创建") }
                }
            },
            trailing = {
                if (code.used) {
                    Tag("已使用", color = scheme.outline, background = scheme.fill)
                } else {
                    Tag("点按复制", color = scheme.available, background = scheme.accentTile(scheme.available))
                }
            },
        )
    }
}

/** 邀请页的一行：左边两行字，右边按钮或标签。字大或屏幕窄、一行放不下时右边换到下一行靠右 */
@Composable
private fun InviteRow(leading: @Composable () -> Unit, trailing: @Composable () -> Unit) {
    SplitRow(
        Modifier
            .fillMaxWidth()
            .heightIn(min = ROW_HEIGHT)
            .wrapContentHeight()
            .padding(horizontal = ROW_PADDING, vertical = 11.dp),
        lineGap = 6.dp,
        leading = leading,
        trailing = trailing,
    )
}

@Composable
private fun Caption(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

/** 占位的几行，中间有细线 */
@Composable
private fun Rows(count: Int, row: @Composable () -> Unit) {
    repeat(count) { index ->
        if (index > 0) SettingDivider()
        row()
    }
}

@Composable
private fun BuyBone() {
    val type = MaterialTheme.typography
    InviteRow(
        leading = {
            Column {
                TextBone(type.bodyLarge, Modifier.width(110.dp))
                TextBone(type.bodySmall, Modifier.width(72.dp))
            }
        },
        trailing = {
            Box(Modifier.minimumInteractiveComponentSize(), contentAlignment = Alignment.Center) {
                Bone(Modifier.size(BUTTON_BONE_WIDTH, ButtonSize.Small.height), CircleShape)
            }
        },
    )
}

@Composable
private fun CodeBone() {
    val type = MaterialTheme.typography
    InviteRow(
        leading = {
            Column {
                TextBone(type.bodyLarge, Modifier.width(160.dp))
                TextBone(type.bodySmall, Modifier.width(96.dp))
            }
        },
        trailing = { TagBone(48.dp) },
    )
}

private val InvitePayment.unit: String
    get() = when (this) {
        InvitePayment.Coin -> "鸡腿"
        InvitePayment.Stardust -> "星辰"
    }
