package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.Balance
import com.coderzoe.seekx.core.CurrentUser
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.TodayProgress
import com.coderzoe.seekx.data.Appearance
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.EqualColumns
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GROUP_CARD_MARGIN
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.LevelBar
import com.coderzoe.seekx.ui.LevelTag
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.RefreshBox
import com.coderzoe.seekx.ui.Segmented
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.TileIcon
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.amberAccent
import com.coderzoe.seekx.ui.blueAccent
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTile
import com.coderzoe.seekx.ui.gained
import com.coderzoe.seekx.ui.greenAccent
import com.coderzoe.seekx.ui.greyAccent
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.indigoAccent
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.purpleAccent
import com.coderzoe.seekx.ui.redAccent
import com.coderzoe.seekx.ui.slateAccent
import com.coderzoe.seekx.ui.tealAccent
import java.util.Locale

/** 顶上那块（我的信息，没登录时是去登录）：头像多大、和右边的字隔多远、四周留多少 */
private val AVATAR_SIZE = 56.dp
private val AVATAR_GAP = 12.dp
private val HEADER_PADDING = PaddingValues(start = 20.dp, end = 12.dp, top = 8.dp, bottom = 10.dp)

/** 没登录时头像位置上那个人形图标多大 */
private val NO_AVATAR_ICON = 30.dp

private val TODAY_BONE = 36.dp
private val CHECK_IN_SHAPE = RoundedCornerShape(10.dp)
private val BANNER_SHAPE = RoundedCornerShape(16.dp)
private val BANNER_SPINNER = 14.dp

/** 外观的三个选项，按这个顺序排 */
private val APPEARANCES = listOf(Appearance.System, Appearance.Light, Appearance.Dark)

/** "我"页上的入口，点了打开的页 */
sealed interface AccountEntry {
    /** 登录页：uid 是要重新登录的账号，添加账号时为 null；note 是打开时要告诉用户的话 */
    data class Login(val uid: Long? = null, val note: String? = null) : AccountEntry

    /** 自己的主页 */
    data class Profile(val uid: Long, val name: String?) : AccountEntry

    data object Collections : AccountEntry
    data object History : AccountEntry
    data object Blocks : AccountEntry
    data object CheckIn : AccountEntry
    data object QuickTools : AccountEntry
    data object GeneralSettings : AccountEntry
    data object Network : AccountEntry
    data object Notifications : AccountEntry
    data object Security : AccountEntry
    data object About : AccountEntry
}

/** "我"页：我的信息和今天的四项，下面收藏、浏览历史、屏蔽，快捷功能、通用设置、账号与安全，外观、清空缓存、关于，退出登录；登录已失效时照登录着的样子，最上面多一条提示重新登录；没登录时是登录按钮和本机能用的几项 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AccountScreen(forum: Forum, onOpen: (AccountEntry) -> Unit, toasts: ToastState, bottomBar: @Composable () -> Unit) {
    val session by forum.login.session.collectAsStateWithLifecycle()
    val appearance by forum.settings.appearance.collectAsStateWithLifecycle()
    val today by forum.attendance.today.collectAsStateWithLifecycle()
    val visits by forum.history.visits.collectAsStateWithLifecycle()
    val balance by forum.wallet.balance.collectAsStateWithLifecycle()
    val collections by forum.collections.count.collectAsStateWithLifecycle()
    val accounts by forum.login.accounts.collectAsStateWithLifecycle()
    val connected by forum.network.inEffect.collectAsStateWithLifecycle()
    val vm: AccountViewModel = viewModel { AccountViewModel(forum.members, forum.attendance, forum.homeSections, forum.settings, forum.login, forum.cache, toasts) }
    val account = session.account
    var confirmingClear by rememberSaveable { mutableStateOf(false) }
    var switching by rememberSaveable { mutableStateOf(false) }
    val openLogin = { uid: Long?, note: String? -> onOpen(AccountEntry.Login(uid, note)) }

    LaunchedEffect(account?.uid, session.user != null) { account?.let { vm.load(it.uid) } }
    LaunchedEffect(Unit) { vm.measureCache() }

    val historyRow: @Composable () -> Unit = {
        ValueRow("浏览历史", "${visits.size}", icon = { TileIcon(painterResource(R.drawable.ic_row_history), MaterialTheme.colorScheme.purpleAccent) }) { onOpen(AccountEntry.History) }
    }
    val blocksRow: @Composable () -> Unit = {
        ValueRow("屏蔽", null, icon = { TileIcon(painterResource(UiR.drawable.ic_block), MaterialTheme.colorScheme.redAccent) }) { onOpen(AccountEntry.Blocks) }
    }
    val settings: @Composable () -> Unit = {
        ToolsCard(loggedIn = account != null, quickTools = availableTools(forum).isNotEmpty(), onOpen)
        Spacer(Modifier.height(GROUP_CARD_GAP))
        AppCard(
            appearance,
            vm::setAppearance,
            network = connected.short,
            onNetwork = { onOpen(AccountEntry.Network) },
            vm.cacheBytes,
            onClearCache = { confirmingClear = true },
            onAbout = { onOpen(AccountEntry.About) },
        )
    }

    Scaffold(bottomBar = bottomBar, snackbarHost = { ToastHost(toasts) }, containerColor = MaterialTheme.colorScheme.groupedBackground) { padding ->
        RefreshBox(
            refreshing = vm.refreshing,
            onRefresh = { account?.let { vm.refresh(it.uid) } },
            modifier = Modifier.padding(padding).fillMaxSize(),
        ) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                Column(Modifier.pageWidth().padding(bottom = GROUP_CARD_GAP)) {
                    if (account != null) {
                        if (session is SessionState.Expired) ExpiredBanner(vm.relogging) { vm.relogin(account.uid) { note -> openLogin(account.uid, note) } }
                        LoggedIn(
                            user = account,
                            balance = balance,
                            collections = collections,
                            today = Today(today, vm.todayLoading.running, reachable = session.user != null) { onOpen(AccountEntry.CheckIn) },
                            settings = settings,
                            onOpen = onOpen,
                            historyRow = historyRow,
                            blocksRow = blocksRow,
                            onSwitch = { switching = true },
                            onLogout = vm::logout,
                        )
                    } else {
                        LoggedOut(historyRow, blocksRow, settings, onSwitch = if (accounts.isEmpty()) null else ({ switching = true })) { openLogin(null, null) }
                    }
                }
            }
        }
    }

    if (switching) {
        AccountSwitcher(
            accounts = accounts,
            current = account?.uid,
            switchTo = forum.login::switchTo,
            remove = forum.login::remove,
            onNeedsLogin = openLogin,
            onAdd = { openLogin(null, null) },
            onDismiss = { switching = false },
        )
    }

    if (confirmingClear) {
        ActionSheet(
            title = null,
            message = CLEAR_CACHE_SCOPE,
            onDismiss = { confirmingClear = false },
            actions = listOf(DialogAction(vm.cacheBytes?.let { "清空 ${sizeText(it)}" } ?: "清空", destructive = true, onClick = vm::clearCache)),
        )
    }
}

/** 清空缓存前写清删哪些 */
private const val CLEAR_CACHE_SCOPE = "清空图片和网页的缓存、通知里存的楼层摘录、浏览历史和草稿"

@Composable
private fun LoggedIn(
    user: CurrentUser,
    balance: Balance?,
    collections: Int?,
    today: Today,
    settings: @Composable () -> Unit,
    onOpen: (AccountEntry) -> Unit,
    historyRow: @Composable () -> Unit,
    blocksRow: @Composable () -> Unit,
    onSwitch: () -> Unit,
    onLogout: () -> Unit,
) {
    var confirmingLogout by rememberSaveable { mutableStateOf(false) }

    Header(user, balance?.coin) { onOpen(AccountEntry.Profile(user.uid, user.name)) }
    TodayRow(today)
    GroupCard {
        ValueRow("收藏", collections?.toString(), icon = { TileIcon(painterResource(R.drawable.ic_row_star), MaterialTheme.colorScheme.amberAccent) }) { onOpen(AccountEntry.Collections) }
        SettingDivider(indented = true)
        historyRow()
        SettingDivider(indented = true)
        blocksRow()
    }
    Spacer(Modifier.height(GROUP_CARD_GAP))
    settings()
    Spacer(Modifier.height(GROUP_CARD_GAP))
    GroupCard {
        ActionRow("切换账号", MaterialTheme.colorScheme.primary, onClick = onSwitch)
        SettingDivider()
        ActionRow("退出登录", MaterialTheme.colorScheme.destructive) { confirmingLogout = true }
    }

    if (confirmingLogout) {
        ActionSheet(
            title = "退出登录？",
            onDismiss = { confirmingLogout = false },
            actions = listOf(DialogAction("退出登录", destructive = true, onClick = onLogout)),
        )
    }
}

/** 登录已失效时最上面的一条：红色淡底，左边图标和"登录已失效"，右边"重新登录"，点了重新登录；正在自动登录时右边转圈写"正在登录" */
@Composable
private fun ExpiredBanner(working: Boolean, onLogin: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier
            .padding(start = GROUP_CARD_MARGIN, end = GROUP_CARD_MARGIN, top = 8.dp, bottom = 4.dp)
            .fillMaxWidth()
            .clip(BANNER_SHAPE)
            .background(scheme.destructiveTile)
            .clickable(enabled = !working, onClickLabel = "重新登录", onClick = onLogin)
            .padding(start = 14.dp, end = 8.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.Outlined.Warning, contentDescription = null, tint = scheme.destructive)
        Text("登录已失效", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        if (working) {
            ArcSpinner(BANNER_SPINNER, scheme.destructive)
            Text("正在登录", style = MaterialTheme.typography.bodyMedium, color = scheme.destructive)
        } else {
            Text("重新登录", style = MaterialTheme.typography.bodyMedium, color = scheme.destructive)
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.destructive)
        }
    }
}

/** 没登录时：顶上那块点了去登录，下面是本机能用的几项，最下面一张卡是登录，和登录着时退出登录同一个位置；手机上还记着账号时（onSwitch 不为 null）登录上面多一行切换账号 */
@Composable
private fun LoggedOut(
    historyRow: @Composable () -> Unit,
    blocksRow: @Composable () -> Unit,
    settings: @Composable () -> Unit,
    onSwitch: (() -> Unit)?,
    onLogin: () -> Unit,
) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onLogin).padding(HEADER_PADDING),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(AVATAR_SIZE).clip(CircleShape).background(scheme.surfaceContainerHighest), contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Person, contentDescription = null, tint = scheme.outline, modifier = Modifier.size(NO_AVATAR_ICON))
        }
        Spacer(Modifier.width(AVATAR_GAP))
        Column(Modifier.weight(1f)) {
            Text("还没有登录", style = MaterialTheme.typography.headlineSmall)
            Text("登录后可以签到、收藏和回帖", style = MaterialTheme.typography.bodySmall, color = scheme.onSurfaceVariant)
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.outline)
    }
    GroupCard {
        historyRow()
        SettingDivider(indented = true)
        blocksRow()
    }
    Spacer(Modifier.height(GROUP_CARD_GAP))
    settings()
    Spacer(Modifier.height(GROUP_CARD_GAP))
    GroupCard {
        if (onSwitch != null) {
            ActionRow("切换账号", MaterialTheme.colorScheme.primary, onClick = onSwitch)
            SettingDivider()
        }
        ActionRow("登录", MaterialTheme.colorScheme.primary, onClick = onLogin)
    }
}

/** 我的信息：头像，右边名字和等级标签，下面经验条和还差多少升级，标签和经验条是帖子里同一级的颜色。还不知道有多少鸡腿时没有经验条 */
@Composable
private fun Header(user: CurrentUser, coin: Int?, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val progress = coin?.let { NodeSeek.levelProgress(user.level, it) }
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(HEADER_PADDING),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Avatar(user.uid, AVATAR_SIZE)
        Spacer(Modifier.width(AVATAR_GAP))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = nameOrUid(user.name, user.uid),
                    style = MaterialTheme.typography.headlineSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                LevelTag(user.level)
            }
            if (progress != null) {
                LevelBar(user.level, progress.fraction, Modifier.fillMaxWidth().padding(top = 8.dp))
                Text(
                    text = progress.toNext?.let { "还差 $it 鸡腿升 Lv ${progress.next}" } ?: "${progress.coin} / ${progress.to} 鸡腿",
                    style = MaterialTheme.typography.bodySmall,
                    color = scheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 5.dp),
                )
            }
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = scheme.outline)
    }
}

/** 今天的进度：progress 为 null 时还没取到，loading 表示正在取，reachable 为 false 时登录已失效、取不到；点签到那一格调 onOpenCheckIn 进签到页 */
private class Today(val progress: TodayProgress?, val loading: Boolean, val reachable: Boolean, val onOpenCheckIn: () -> Unit)

/** 今天的四项，只有字，放在我的信息下面、只靠间距分开：签到、发帖得鸡腿、评论得鸡腿、免费投喂；拿到的数照常、"/上限"小一号淡一些，签过了是绿色的"+N"。签到那一格点了进签到页 */
@Composable
private fun TodayRow(today: Today) {
    val progress = today.progress
    val gauges = listOf(
        progress?.let { it.postCoins to it.maxPostCoins } to "发帖得鸡腿",
        progress?.let { it.commentCoins to it.maxCommentCoins } to "评论得鸡腿",
        progress?.let { it.freeLikes.used to it.freeLikes.max } to "免费投喂",
    )
    Skeleton(active = today.loading) {
        EqualColumns(spacing = 12.dp, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 16.dp)) {
            CheckInCell(today)
            gauges.forEach { (value, label) -> TodayCell(label) { TodayValue(value?.let { (done, max) -> outOf(done, max) }, today.reachable) } }
        }
    }
}

/** 签到那一格，点了进签到页：签过了是绿色的"+N 已签到"；没签时是签到按钮的样子 */
@Composable
private fun CheckInCell(today: Today) {
    val scheme = MaterialTheme.colorScheme
    val gain = today.progress?.checkIn
    val open = Modifier.clickable(onClickLabel = "打开签到页", onClick = today.onOpenCheckIn)
    when {
        today.progress == null -> TodayCell("签到", open) { TodayValue(null, today.reachable) }
        gain != null -> TodayCell("已签到", open) { TodayValue(AnnotatedString("+$gain"), today.reachable, scheme.gained) }
        else -> TodayCell(NodeSeek.CHECK_IN_UNSIGNED, open) {
            Box(Modifier.clip(CHECK_IN_SHAPE).background(scheme.primary).padding(horizontal = 12.dp, vertical = 2.dp)) {
                Text("签到", style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold), color = scheme.onPrimary)
            }
        }
    }
}

/** 今天四项的一格：上面是 value，下面是名字 */
@Composable
private fun TodayCell(label: String, modifier: Modifier = Modifier, value: @Composable () -> Unit) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        value()
        Text(
            text = label,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

/** 今天四项里的数，为 null 时没有：还没取到画成灰块，登录已失效取不到（reachable 为 false）写"—" */
@Composable
private fun TodayValue(value: AnnotatedString?, reachable: Boolean, color: Color = Color.Unspecified) {
    val style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold)
    when {
        value != null -> Text(value, style = style, color = color)
        reachable -> TextBone(style, Modifier.width(TODAY_BONE))
        else -> Text("—", style = style, color = MaterialTheme.colorScheme.outline)
    }
}

/** "已经拿了几个/上限"：拿到的数照常，"/上限"小一号、淡一些 */
@Composable
private fun outOf(done: Int, max: Int): AnnotatedString {
    val limit = SpanStyle(fontSize = MaterialTheme.typography.labelMedium.fontSize, fontWeight = FontWeight.Normal, color = MaterialTheme.colorScheme.outline)
    return buildAnnotatedString {
        append(done.toString())
        withStyle(limit) { append("/$max") }
    }
}

/** 功能和账号那张卡：快捷功能（quickTools 为 true，也就是里面有能用的项时才有）、通用设置、消息通知和账号与安全（登录后才有） */
@Composable
private fun ToolsCard(loggedIn: Boolean, quickTools: Boolean, onOpen: (AccountEntry) -> Unit) {
    val scheme = MaterialTheme.colorScheme
    GroupCard {
        if (quickTools) {
            ValueRow("快捷功能", null, icon = { TileIcon(painterResource(R.drawable.ic_row_widgets), scheme.blueAccent) }) { onOpen(AccountEntry.QuickTools) }
            SettingDivider(indented = true)
        }
        ValueRow("通用设置", null, icon = { TileIcon(painterResource(R.drawable.ic_row_tune), scheme.indigoAccent) }) { onOpen(AccountEntry.GeneralSettings) }
        if (loggedIn) {
            SettingDivider(indented = true)
            ValueRow("消息通知", null, icon = { TileIcon(painterResource(R.drawable.ic_row_notifications), scheme.redAccent) }) { onOpen(AccountEntry.Notifications) }
            SettingDivider(indented = true)
            ValueRow("账号与安全", null, icon = { TileIcon(painterResource(R.drawable.ic_row_shield), scheme.tealAccent) }) { onOpen(AccountEntry.Security) }
        }
    }
}

/** app 本身那张卡：外观，网络配置（右边写现在走代理还是直连，都不是时不写），清空缓存（右边写占了多少，还没算出来时不写），关于 */
@Composable
private fun AppCard(
    appearance: Appearance,
    onAppearance: (Appearance) -> Unit,
    network: String?,
    onNetwork: () -> Unit,
    cacheBytes: Long?,
    onClearCache: () -> Unit,
    onAbout: () -> Unit,
) {
    GroupCard {
        SettingRow("外观", icon = { TileIcon(painterResource(R.drawable.ic_row_contrast), MaterialTheme.colorScheme.indigoAccent) }) {
            Segmented(APPEARANCES, appearance, label = ::appearanceLabel, onSelect = onAppearance)
        }
        SettingDivider(indented = true)
        ValueRow("网络配置", network, icon = { TileIcon(painterResource(R.drawable.ic_row_language), MaterialTheme.colorScheme.greenAccent) }, onClick = onNetwork)
        SettingDivider(indented = true)
        ValueRow("清空缓存", cacheBytes?.let(::sizeText), icon = { TileIcon(painterResource(R.drawable.ic_row_clean), MaterialTheme.colorScheme.greyAccent) }, onClick = onClearCache)
        SettingDivider(indented = true)
        ValueRow("关于", null, icon = { TileIcon(painterResource(R.drawable.ic_row_info), MaterialTheme.colorScheme.slateAccent) }, onClick = onAbout)
    }
}

/** 占的空间写成"86.4 MB"这样，不到 1 MB 时写几 KB */
private fun sizeText(bytes: Long): String = when {
    bytes >= GIGABYTE -> "%.1f GB".format(Locale.ROOT, bytes.toDouble() / GIGABYTE)
    bytes >= MEGABYTE -> "%.1f MB".format(Locale.ROOT, bytes.toDouble() / MEGABYTE)
    else -> "${(bytes + KILOBYTE - 1) / KILOBYTE} KB"
}

private const val KILOBYTE = 1024L
private const val MEGABYTE = KILOBYTE * 1024
private const val GIGABYTE = MEGABYTE * 1024

private fun appearanceLabel(appearance: Appearance) = when (appearance) {
    Appearance.System -> "自动"
    Appearance.Light -> "浅色"
    Appearance.Dark -> "深色"
}
