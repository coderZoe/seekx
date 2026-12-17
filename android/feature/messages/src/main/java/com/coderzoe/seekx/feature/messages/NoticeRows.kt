package com.coderzoe.seekx.feature.messages

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.CommentNotice
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Notice
import com.coderzoe.seekx.core.SiteUser
import com.coderzoe.seekx.core.SystemNotice
import com.coderzoe.seekx.data.FloorContent
import com.coderzoe.seekx.data.FloorContents
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.ContentBlock
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PostTarget
import com.coderzoe.seekx.ui.PostTitleLabel
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.RichText
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.TEXT_ANCHOR_SHAPE
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.openUserOnClick
import com.coderzoe.seekx.ui.reacted
import com.coderzoe.seekx.ui.relativeTime
import java.time.Instant

private val AVATAR_SIZE = 44.dp
private val ROW_PADDING = 16.dp
private val TEXT_START = ROW_PADDING + AVATAR_SIZE + 12.dp

/** 通知列表还在取时画几行占位，内容还没取到时那一行多长 */
private const val NOTICE_BONES = 8
private const val EXCERPT_BONE = 0.6f
private val EXCERPT_BAR = 3.dp
private val PILL_ICON = 15.dp
private const val EXCERPT_LINES = 2
private const val WORDS_LINES = 4

/** 楼层内容取的时候出错了，再滑动或下次打开这个列表时会重新取 */
private const val NOT_LOADED = "内容没取到"

/** 一条通知的内容和点开后去的地方 */
@Composable
internal fun NoticeRowView(
    row: Notice,
    contents: FloorContents,
    upvoted: Boolean,
    upvoting: Boolean,
    context: ContentContext,
    onOpenPost: (PostTarget) -> Unit,
    onReply: (CommentNotice) -> Unit,
    onUpvote: (CommentNotice) -> Unit,
) {
    when (row) {
        is CommentNotice -> CommentRow(row, contents, upvoted, upvoting, context, onOpenPost, onReply, onUpvote)
        is SystemNotice.CommentReacted -> {
            val content = contents[row.floor]
            val title = content.snippet?.title
            NoticeFrame(row.user, context.openUser, row.reaction.onComment(), row.time, { onOpenPost(PostTarget(row.floor.postId, title, row.floor.floor)) }) {
                Excerpt(content, context)
                PostTitle(title)
            }
        }
        is SystemNotice.PostReacted ->
            NoticeFrame(row.user, context.openUser, row.reaction.onPost(), row.time, { onOpenPost(PostTarget(row.postId, row.title)) }) {
                PostTitle(row.title)
            }
        is SystemNotice.NewPost -> {
            val content = contents[row.floor]
            NoticeFrame(row.user, context.openUser, NEW_POST_LABEL, row.time, { onOpenPost(PostTarget(row.postId, content.snippet?.title)) }) {
                when (content) {
                    FloorContent.Loading -> Placeholder()
                    FloorContent.Gone -> MetaText("这个帖子已经看不到了")
                    FloorContent.Failed -> MetaText(NOT_LOADED)
                    is FloorContent.Ready -> PostTitle(content.snippet.title)
                }
            }
        }
        is SystemNotice.Other -> SystemRow(row, context)
    }
}

/** 小红书式的一行：头像、名字、做了什么和时间，下面是内容 */
@Composable
private fun NoticeFrame(
    user: SiteUser,
    openUser: ((uid: Long, name: String?, anchor: CardAnchor?) -> Unit)?,
    action: String,
    time: Instant?,
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    NoticeLayout(
        modifier = Modifier.clickable(onClick = onClick),
        avatar = { Avatar(user.uid, AVATAR_SIZE, Modifier.openUserOnClick(user.uid, user.name, openUser)) },
        name = {
            Text(
                text = nameOrUid(user.name, user.uid),
                style = MaterialTheme.typography.titleSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.openUserOnClick(user.uid, user.name, openUser, TEXT_ANCHOR_SHAPE),
            )
        },
        action = {
            Text(
                text = "$action  ${relativeTime(time)}",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        },
        content = content,
    )
}

/** 通知列表还在取时的占位：几行和真的通知一样的排版 */
@Composable
internal fun NoticeListBone(modifier: Modifier) {
    val type = MaterialTheme.typography
    Skeleton {
        LazyColumn(modifier, userScrollEnabled = false) {
            items(NOTICE_BONES) {
                NoticeLayout(
                    modifier = Modifier,
                    avatar = { AvatarBone(AVATAR_SIZE) },
                    name = { TextBone(type.titleSmall, Modifier.width(80.dp)) },
                    action = { TextBone(type.bodySmall, Modifier.width(110.dp)) },
                    content = { TextBone(type.bodyMedium, Modifier.fillMaxWidth(EXCERPT_BONE)) },
                )
            }
        }
    }
}

/** 一行通知的排版：左边头像，右边名字、做了什么和时间，下面是内容，底下一条从文字开头画起的细线 */
@Composable
private fun NoticeLayout(
    modifier: Modifier,
    avatar: @Composable () -> Unit,
    name: @Composable () -> Unit,
    action: @Composable () -> Unit,
    content: @Composable () -> Unit,
) {
    Row(modifier.fillMaxWidth().padding(horizontal = ROW_PADDING, vertical = 12.dp)) {
        avatar()
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            name()
            action()
            content()
        }
    }
    HorizontalDivider(Modifier.padding(start = TEXT_START), color = MaterialTheme.colorScheme.hairline)
}

@Composable
private fun CommentRow(
    notice: CommentNotice,
    contents: FloorContents,
    upvoted: Boolean,
    upvoting: Boolean,
    context: ContentContext,
    onOpenPost: (PostTarget) -> Unit,
    onReply: (CommentNotice) -> Unit,
    onUpvote: (CommentNotice) -> Unit,
) {
    val content = contents[notice.floor]
    val relation = contents.relation(notice)
    val original = contents.original(notice)
    NoticeFrame(notice.user, context.openUser, relation.label(), notice.time, { onOpenPost(PostTarget(notice.floor.postId, notice.title, notice.floor.floor)) }) {
        when (content) {
            FloorContent.Loading -> Placeholder()
            FloorContent.Gone -> MetaText("这条评论已经看不到了")
            FloorContent.Failed -> MetaText(NOT_LOADED)
            is FloorContent.Ready -> if (content.snippet.inlines.isNotEmpty()) {
                RichText(inlines = content.snippet.inlines, style = MaterialTheme.typography.bodyMedium, context = context, maxLines = WORDS_LINES)
            }
        }
        if (original != null) Excerpt(original, context)
        PostTitle(notice.title)
        Row(Modifier.padding(top = 2.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ActionPill(UiR.drawable.ic_reply, "回复", active = false) { onReply(notice) }
            ActionPill(UiR.drawable.ic_upvote, "赞", active = upvoted, busy = upvoting) { onUpvote(notice) }
        }
    }
}

/** 系统通知原样显示，链接可以点 */
@Composable
private fun SystemRow(notice: SystemNotice.Other, context: ContentContext) {
    Row(Modifier.fillMaxWidth().padding(horizontal = ROW_PADDING, vertical = 12.dp)) {
        Avatar(NodeSeek.SYSTEM_UID, AVATAR_SIZE)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            MetaText(relativeTime(notice.time))
            notice.blocks.forEachIndexed { index, block ->
                ContentBlock(block, context, trimTop = index == 0, trimBottom = index == notice.blocks.lastIndex)
            }
        }
    }
    HorizontalDivider(Modifier.padding(start = TEXT_START), color = MaterialTheme.colorScheme.hairline)
}

/** 引用出来的一段话，左边一道竖线。还没取到时显示占位，看不到了或没取到时说明一下 */
@Composable
private fun Excerpt(content: FloorContent, context: ContentContext) {
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Row(Modifier.height(IntrinsicSize.Min)) {
        Box(Modifier.width(EXCERPT_BAR).fillMaxHeight().clip(CircleShape).background(MaterialTheme.colorScheme.outlineVariant))
        Spacer(Modifier.width(8.dp))
        when (content) {
            FloorContent.Loading -> Placeholder()
            FloorContent.Gone -> MetaText("内容已经看不到了")
            FloorContent.Failed -> MetaText(NOT_LOADED)
            is FloorContent.Ready -> CompositionLocalProvider(LocalContentColor provides muted) {
                RichText(inlines = content.snippet.inlines, style = MaterialTheme.typography.bodyMedium, context = context, maxLines = EXCERPT_LINES)
            }
        }
    }
}

/** 通知出自哪个帖子，没有标题时不显示 */
@Composable
private fun PostTitle(title: String?) {
    if (!title.isNullOrEmpty()) PostTitleLabel(title)
}

/** 内容还在取的时候占位，和一行摘录一样高 */
@Composable
private fun Placeholder() {
    Skeleton { TextBone(MaterialTheme.typography.bodyMedium, Modifier.fillMaxWidth(EXCERPT_BONE)) }
}

/** 评论通知下面的操作：发出去、站点还没回话（busy）时图标换成同色的小转圈，点了不起作用 */
@Composable
private fun ActionPill(@DrawableRes icon: Int, label: String, active: Boolean, busy: Boolean = false, onClick: () -> Unit) {
    val color = if (active) MaterialTheme.colorScheme.reacted else MaterialTheme.colorScheme.onSurfaceVariant
    Row(
        Modifier
            .minimumInteractiveComponentSize()
            .clip(CircleShape)
            .clickable(enabled = !busy, interactionSource = null, indication = ButtonPress, role = Role.Button, onClick = onClick)
            .background(MaterialTheme.colorScheme.surfaceContainerHigh)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (busy) ArcSpinner(PILL_ICON, color) else Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(PILL_ICON))
        Spacer(Modifier.width(4.dp))
        Text(label, style = MaterialTheme.typography.labelMedium, color = color)
    }
}
