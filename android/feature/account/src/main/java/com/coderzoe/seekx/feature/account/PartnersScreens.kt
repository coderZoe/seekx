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
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import coil3.compose.AsyncImage
import com.coderzoe.seekx.core.FriendSite
import com.coderzoe.seekx.core.FriendsPage
import com.coderzoe.seekx.core.Inline
import com.coderzoe.seekx.core.Provider
import com.coderzoe.seekx.core.ProvidersPage
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.ListLoading
import com.coderzoe.seekx.ui.ListNote
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.RichText
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.logoTile
import com.coderzoe.seekx.ui.onLogoTile
import com.coderzoe.seekx.ui.openOrToast
import com.coderzoe.seekx.ui.pageWidth
import com.coderzoe.seekx.ui.softFill

/** 商家标志的格子最窄多宽，一行能放几个就放几个 */
private val PROVIDER_MIN_WIDTH = 150.dp
private val PROVIDER_HEIGHT = 64.dp
private val PROVIDER_LOGO_HEIGHT = 36.dp

private val TILE_SHAPE = RoundedCornerShape(12.dp)
private val TILE_GAP = 10.dp

private val FRIEND_AVATAR = 34.dp
private val FRIEND_AVATAR_SHAPE = RoundedCornerShape(8.dp)
private val FRIEND_ROW_START = 16.dp
private val FRIEND_AVATAR_GAP = 12.dp
private val OUTSIDE_ICON = 18.dp

/** 合作商家：照网页的合作商家页，一格一个商家的标志，点了进商家的主页；最下面是网页写的申请方式 */
@Composable
fun ProvidersScreen(forum: Forum, onBack: () -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val vm: PartnerPageViewModel<ProvidersPage> = viewModel { PartnerPageViewModel(forum.partners::providers) }
    val links = rememberNoteLinks(vm.toasts, onOpenPost, onOpenProfile)
    val grid = rememberLazyGridState()
    PartnerPage("合作商家", vm, grid.canScrollBackward, onBack) { page ->
        LazyVerticalGrid(
            columns = GridCells.Adaptive(PROVIDER_MIN_WIDTH),
            modifier = Modifier.pageWidth().fillMaxSize(),
            state = grid,
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(TILE_GAP),
            verticalArrangement = Arrangement.spacedBy(TILE_GAP),
        ) {
            items(page.providers) { provider -> ProviderTile(provider) { onOpenProfile(provider.uid, provider.name) } }
            item(span = { GridItemSpan(maxLineSpan) }) { PartnerNote(page.note, links) }
        }
    }
}

/** 友站链接：照网页的友站链接页，一行一个友站的头像、名字和网址，点了在浏览器打开；最下面是网页写的交换友链方式 */
@Composable
fun FriendsScreen(forum: Forum, onBack: () -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit, onOpenPost: (PostTarget) -> Unit) {
    val vm: PartnerPageViewModel<FriendsPage> = viewModel { PartnerPageViewModel(forum.partners::friends) }
    val context = LocalContext.current
    val links = rememberNoteLinks(vm.toasts, onOpenPost, onOpenProfile)
    val scroll = rememberScrollState()
    PartnerPage("友站链接", vm, scroll.canScrollBackward, onBack) { page ->
        Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(top = 12.dp, bottom = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            GroupCard {
                page.sites.forEachIndexed { index, site ->
                    if (index > 0) HorizontalDivider(Modifier.padding(start = FRIEND_ROW_START + FRIEND_AVATAR + FRIEND_AVATAR_GAP), color = MaterialTheme.colorScheme.hairline)
                    FriendRow(site) { context.openOrToast(site.url, vm.toasts::show) }
                }
            }
            PartnerNote(page.note, links, Modifier.pageWidth().padding(horizontal = 16.dp))
        }
    }
}

/** 合作商家和友站链接的页：进来取一次，取到前转圈，取不到时写原因、能重试 */
internal class PartnerPageViewModel<T>(private val fetch: suspend () -> T) : ViewModel() {
    val toasts = ToastState()

    var page by mutableStateOf<T?>(null)
        private set

    /** 取不到时给用户看的原因 */
    var failure by mutableStateOf<String?>(null)
        private set

    private val loading = Work(viewModelScope, Throwable::userMessage) { failure = it }

    init {
        load()
    }

    fun load() {
        failure = null
        loading.restart { page = fetch() }
    }
}

/** 两页共用的外框：标题栏，取到后是 content，取到前转圈，取不到时写原因 */
@Composable
private fun <T> PartnerPage(title: String, vm: PartnerPageViewModel<T>, scrolled: Boolean, onBack: () -> Unit, content: @Composable (T) -> Unit) {
    Scaffold(
        topBar = {
            TopBar(
                title = { Text(title) },
                navigation = { BackButton(onBack) },
                lined = scrolled,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Box(Modifier.padding(padding).fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            val page = vm.page
            val failure = vm.failure
            when {
                page != null -> content(page)
                failure != null -> ListNote(failure, Modifier.padding(top = 32.dp), action = "重试", onAction = vm::load)
                else -> ListLoading(Modifier.padding(top = 24.dp))
            }
        }
    }
}

/** 一格商家：白底上的标志，没有标志或加载不出来时写名字 */
@Composable
private fun ProviderTile(provider: Provider, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    var failed by remember(provider.logo) { mutableStateOf(false) }
    Box(
        Modifier.fillMaxWidth().height(PROVIDER_HEIGHT).clip(TILE_SHAPE).background(scheme.logoTile).clickable(onClick = onClick).padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (provider.logo != null && !failed) {
            AsyncImage(
                model = provider.logo,
                contentDescription = provider.name,
                contentScale = ContentScale.Fit,
                onError = { failed = true },
                modifier = Modifier.fillMaxWidth().height(PROVIDER_LOGO_HEIGHT),
            )
        } else {
            Text(provider.name, style = MaterialTheme.typography.titleSmall, color = scheme.onLogoTile, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** 一行友站：圆角方块的头像，名字和网址，右边是在外面打开的图标 */
@Composable
private fun FriendRow(site: FriendSite, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(start = FRIEND_ROW_START, end = 14.dp, top = 9.dp, bottom = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AsyncImage(
            model = site.avatar,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(FRIEND_AVATAR).clip(FRIEND_AVATAR_SHAPE).background(scheme.softFill),
        )
        Spacer(Modifier.width(FRIEND_AVATAR_GAP))
        Column(Modifier.weight(1f)) {
            Text(site.name, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(site.address, style = MaterialTheme.typography.bodySmall, color = scheme.outline, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Icon(painterResource(UiR.drawable.ic_open_in_new), contentDescription = null, tint = scheme.outline, modifier = Modifier.padding(start = 8.dp).size(OUTSIDE_ICON))
    }
}

/** 页面最下面网页写的那段说明，居中，里面的链接照网页的去处打开 */
@Composable
private fun PartnerNote(note: List<Inline>, links: ContentContext, modifier: Modifier = Modifier) {
    if (note.isEmpty()) return
    RichText(
        note,
        MaterialTheme.typography.bodySmall.copy(color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center),
        links,
        modifier.fillMaxWidth().padding(top = 14.dp),
    )
}

/** 说明里的链接：站内的帖子在 app 里打开，用户主页进主页，站外的交给系统 */
@Composable
private fun rememberNoteLinks(toasts: ToastState, onOpenPost: (PostTarget) -> Unit, onOpenProfile: (uid: Long, name: String?) -> Unit): ContentContext {
    val context = LocalContext.current
    val openPost by rememberUpdatedState(onOpenPost)
    val openProfile by rememberUpdatedState(onOpenProfile)
    return remember(context, toasts) {
        ContentContext(
            openPost = { openPost(it) },
            openProfile = { uid -> openProfile(uid, null) },
            openOutside = { context.openOrToast(it, toasts::show) },
            toast = toasts::show,
        )
    }
}
