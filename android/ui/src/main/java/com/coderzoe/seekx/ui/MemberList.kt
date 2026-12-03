package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.MemberSummary

private val ROW_AVATAR = 48.dp
private val CARD_SHAPE = RoundedCornerShape(12.dp)

/** 第一次加载时画的占位卡片数，列表只会画出屏幕放得下的那几张 */
private const val BONE_CARDS = 10

/** 一列人，每人一张卡片，点一张直接进这个人的主页；trailing 不为 null 时卡片右边放它给的东西 */
@Composable
fun MemberList(
    members: List<MemberSummary>,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    modifier: Modifier = Modifier,
    state: LazyListState = rememberLazyListState(),
    trailing: (@Composable (MemberSummary) -> Unit)? = null,
) {
    LazyColumn(modifier, state = state, contentPadding = listPadding(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items(members, key = { it.uid }) { member -> MemberCard(member, trailing?.let { { it(member) } }) { onOpenProfile(member.uid, member.name) } }
    }
}

/** 找人的结果：正在找时画占位卡片，出错时写原因、能重试，没找到时说没有，找到了一人一张卡片；members 为 null 是还没找过，什么都不画。trailing 见 [MemberList] */
@Composable
fun MemberResults(
    members: List<MemberSummary>?,
    loading: Boolean,
    error: String?,
    onRetry: () -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    modifier: Modifier = Modifier,
    state: LazyListState = rememberLazyListState(),
    trailing: (@Composable (MemberSummary) -> Unit)? = null,
) {
    when {
        loading -> MemberListBone(modifier)
        error != null -> StatusView(Icons.Outlined.Warning, "搜索失败", modifier, detail = error, action = StatusAction("重试", onRetry))
        members == null -> Unit
        members.isEmpty() -> StatusView(Icons.Outlined.Person, "没有找到用户", modifier)
        else -> MemberList(members, onOpenProfile, modifier, state = state, trailing = trailing)
    }
}

/** 名单还在取时的占位：几张和 [MemberList] 一样的卡片 */
@Composable
fun MemberListBone(modifier: Modifier = Modifier) {
    Skeleton {
        LazyColumn(modifier, contentPadding = listPadding(), verticalArrangement = Arrangement.spacedBy(12.dp), userScrollEnabled = false) {
            items(BONE_CARDS) { MemberCardBone() }
        }
    }
}

@Composable
private fun listPadding() = PaddingValues(
    start = 16.dp,
    end = 16.dp,
    top = 16.dp,
    bottom = 16.dp + WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding(),
)

/** 一张卡片：头像、名字，下面是等级、主题帖和评论数（字大放不下时折行），右边是 trailing */
@Composable
private fun MemberCard(member: MemberSummary, trailing: (@Composable () -> Unit)?, onClick: () -> Unit) {
    CardBox(onClick) {
        MemberCardLayout(
            trailing = trailing,
            avatar = { Avatar(member.uid, ROW_AVATAR) },
            name = {
                Text(
                    text = nameOrUid(member.name, member.uid),
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            },
            meta = {
                Text(
                    text = "Lv ${member.level} · 主题帖 ${member.posts} · 评论 ${member.comments}",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            },
        )
    }
}

/** 卡片的占位，和 [MemberCard] 用同一个排版 */
@Composable
private fun MemberCardBone() {
    CardBox(onClick = null) {
        MemberCardLayout(
            avatar = { AvatarBone(ROW_AVATAR) },
            name = { TextBone(MaterialTheme.typography.titleSmall, Modifier.width(88.dp)) },
            meta = { TextBone(MaterialTheme.typography.bodySmall, Modifier.width(150.dp)) },
        )
    }
}

/** 卡片的底：圆角、比页面深一档；onClick 不为 null 时整张能点 */
@Composable
private fun CardBox(onClick: (() -> Unit)?, content: @Composable () -> Unit) {
    val card = Modifier.fillMaxWidth().clip(CARD_SHAPE).background(MaterialTheme.colorScheme.surfaceContainerHighest)
    Box(if (onClick != null) card.clickable(onClick = onClick) else card) { content() }
}

/** 卡片的排版：左边头像，旁边上下两行；有 trailing 时放在最右边，一行放不下时换到下一行靠右 */
@Composable
private fun MemberCardLayout(
    avatar: @Composable () -> Unit,
    name: @Composable () -> Unit,
    meta: @Composable () -> Unit,
    trailing: (@Composable () -> Unit)? = null,
) {
    val person: @Composable () -> Unit = {
        Row(verticalAlignment = Alignment.CenterVertically) {
            avatar()
            Spacer(Modifier.width(16.dp))
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                name()
                meta()
            }
        }
    }
    val padding = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)
    if (trailing == null) Box(padding) { person() } else SplitRow(padding, gap = 12.dp, lineGap = 8.dp, leading = person, trailing = trailing)
}
