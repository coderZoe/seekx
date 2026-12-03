package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.HomeSection
import com.coderzoe.seekx.data.BlockedReplies
import com.coderzoe.seekx.data.ChosenSections
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.HomeSections
import com.coderzoe.seekx.data.SecondTab
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.Segmented
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.SettingStatus
import com.coderzoe.seekx.ui.SwitchRow
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.SettingFocus
import com.coderzoe.seekx.ui.SettingFocusRequest
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/** 屏蔽的人的回复的两种显示，先不显示（和网页一样）再折叠 */
private val BLOCKED_REPLY_CHOICES = listOf(BlockedReplies.Hidden, BlockedReplies.Folded)

private fun blockedRepliesLabel(choice: BlockedReplies) = when (choice) {
    BlockedReplies.Hidden -> "不显示"
    BlockedReplies.Folded -> "折叠"
}

/** 底部栏首页右边那一格的两种选择，先推荐阅读（默认）再邮箱 */
private val SECOND_TAB_CHOICES = listOf(SecondTab.Award, SecondTab.Mail)

private fun secondTabLabel(choice: SecondTab) = when (choice) {
    SecondTab.Award -> "推荐阅读"
    SecondTab.Mail -> "邮箱"
}

/** 第一组的小标题比别的组再往下一点，离标题栏远一些 */
private val TOP_GAP = 2.dp

/** 通用设置：app 怎么显示、处理论坛内容的开关，按首页显示的版块（登录后才有）、显示（最后是底部栏首页右边那一格放推荐阅读还是邮箱）、过滤（屏蔽的人的回复不显示还是折叠，登录后才有）、编辑分组；首页版块存在站点上，别的只存在这台手机上 */
@Composable
fun GeneralSettingsScreen(forum: Forum, focus: String?, onBack: () -> Unit) {
    val settings = forum.settings
    val session by forum.login.session.collectAsStateWithLifecycle()
    val hideHighLevelPosts by settings.hideHighLevelPosts.collectAsStateWithLifecycle()
    val hidePinnedPosts by settings.hidePinnedPosts.collectAsStateWithLifecycle()
    val blockedReplies by settings.blockedReplies.collectAsStateWithLifecycle()
    val markVisited by settings.markVisited.collectAsStateWithLifecycle()
    val showLevels by settings.showLevels.collectAsStateWithLifecycle()
    val showSignatures by settings.showSignatures.collectAsStateWithLifecycle()
    val secondTab by settings.secondTab.collectAsStateWithLifecycle()
    val offerDrafts by settings.offerDrafts.collectAsStateWithLifecycle()
    val vm: GeneralSettingsViewModel = viewModel { GeneralSettingsViewModel(forum.homeSections) }
    val chosen by vm.sections.collectAsStateWithLifecycle()
    val scroll = rememberScrollState()
    val uid = session.user?.uid

    LaunchedEffect(uid) { if (uid != null) vm.ensure() }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("通用设置") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        snackbarHost = { ToastHost(vm.toasts) },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        SettingFocus(focus?.let(::SettingFocusRequest)) {
            Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
                Spacer(Modifier.height(TOP_GAP))
                if (uid != null) {
                    GroupTitle("首页显示的版块")
                    HomeSectionsCard(chosen, vm::toggle, vm::retry)
                }
                GroupTitle("显示")
                GroupCard() {
                    SwitchRow("标出看过的帖子", markVisited, settings::setMarkVisited, subtitle = "帖子列表里看过的标题换一种颜色")
                    SettingDivider()
                    SwitchRow("楼层作者的等级", showLevels, settings::setShowLevels)
                    SettingDivider()
                    SwitchRow("楼层签名", showSignatures, settings::setShowSignatures)
                    SettingDivider()
                    SettingRow("底部栏") {
                        Segmented(SECOND_TAB_CHOICES, secondTab, label = ::secondTabLabel, onSelect = settings::setSecondTab)
                    }
                }
                GroupTitle("过滤")
                GroupCard() {
                    SwitchRow("隐藏高权限帖", hideHighLevelPosts, settings::setHideHighLevelPosts, subtitle = "阅读等级比我高的帖子不在列表里显示")
                    SettingDivider()
                    SwitchRow("不显示置顶帖", hidePinnedPosts, settings::setHidePinnedPosts, subtitle = "连同首页轮播的置顶一起不显示")
                    if (uid != null) {
                        SettingDivider()
                        SettingRow("屏蔽的人的回复") {
                            Segmented(BLOCKED_REPLY_CHOICES, blockedReplies, label = ::blockedRepliesLabel, onSelect = settings::setBlockedReplies)
                        }
                    }
                }
                GroupTitle("编辑")
                GroupCard(Modifier.padding(bottom = 16.dp)) {
                    SwitchRow("草稿", offerDrafts, settings::setOfferDrafts)
                }
            }
        }
    }
}

/** 首页版块的开关，一个分区一行；还不知道时是"正在加载…"，取不到时写原因、点了重试 */
@Composable
private fun HomeSectionsCard(chosen: ChosenSections, onToggle: (HomeSection) -> Unit, onRetry: () -> Unit) {
    GroupCard {
        when (chosen) {
            is ChosenSections.Known -> chosen.sections.forEachIndexed { index, section ->
                if (index > 0) SettingDivider()
                SwitchRow(section.category.name, section.shown, { onToggle(section) })
            }
            is ChosenSections.Failed -> SettingStatus(chosen.reason, onRetry)
            ChosenSections.Unknown -> SettingStatus(null, onRetry)
        }
    }
}

/** 通用设置页里要等站点的部分：首页显示的版块直接用内存里的（进"我"页时提前取好），还不知道时取一次；拨开关的结果由数据层记下，站点拒绝时提示原因 */
internal class GeneralSettingsViewModel(private val homeSections: HomeSections) : ViewModel() {
    val sections: StateFlow<ChosenSections> = homeSections.sections
    val toasts = ToastState()
    private val saving = Work(viewModelScope, Throwable::userMessage) { reason -> toasts.show(Toast.failed(reason)) }

    fun ensure() {
        viewModelScope.launch { homeSections.ensure() }
    }

    fun retry() {
        viewModelScope.launch { homeSections.refresh() }
    }

    fun toggle(section: HomeSection) = saving.launch { homeSections.set(section.category.key, !section.shown) }
}
