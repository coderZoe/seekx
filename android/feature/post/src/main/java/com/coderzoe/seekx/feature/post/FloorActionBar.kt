package com.coderzoe.seekx.feature.post

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.Reaction
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.Bone
import com.coderzoe.seekx.ui.PlainPress
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.compactCount
import com.coderzoe.seekx.ui.fadedText
import com.coderzoe.seekx.ui.reacted

private val ACTION_ICON_SIZE = 15.dp
private val REACTION_GAP = 3.dp
private val ACTION_PADDING = PaddingValues(horizontal = 9.dp, vertical = 11.dp)
private val FOOT_MODIFIER = Modifier.fillMaxWidth().padding(top = 2.dp, bottom = 4.dp)

/** 占位里表态按钮和图标按钮的个数，按钮上的数字按两个字宽占位 */
private const val REACTIONS = 3
private const val ACTIONS = 2
private const val COUNT_BONE_CHARS = 2

private const val POP_SCALE = 1.6f

/** 楼层上要登录才能做的操作 */
internal interface FloorActions {
    /** 这一层是不是现在登录的账号发的，是的话能编辑，不能回复 */
    fun isMine(comment: Comment): Boolean

    /** 能不能回复、引用、编辑：照网页，只读帖子里只有管理员能，普通用户的这几个按钮不显示 */
    val writable: Boolean

    /** 点赞、投喂鸡腿、反对 */
    fun react(comment: Comment, reaction: Reaction)

    /** 这一层的这个表态发出去了、站点还没回话 */
    fun reacting(comment: Comment, reaction: Reaction): Boolean

    fun quote(comment: Comment)
    fun reply(comment: Comment)
    fun edit(comment: Comment)
}

/** 楼层底部：左边是回复数，右边是表态和操作；没登录时 actions 为 null，只显示数字 */
@Composable
internal fun FloorFoot(row: FloorRow.Foot, actions: FloorActions?, onToggleReplies: () -> Unit) {
    val comment = row.comment
    Row(FOOT_MODIFIER, verticalAlignment = Alignment.CenterVertically) {
        if (row.replyCount > 0) RepliesButton(row, onToggleReplies)
        FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.End) {
            ReactionButton(UiR.drawable.ic_upvote, "点赞", comment.upvoteCount, comment.upvoted, Reaction.Upvote, comment, actions)
            ReactionButton(UiR.drawable.ic_chicken, "投喂鸡腿", comment.likeCount, comment.liked, Reaction.Like, comment, actions)
            ReactionButton(R.drawable.ic_dislike, "反对", comment.dislikeCount, comment.disliked, Reaction.Dislike, comment, actions)
            if (actions != null && actions.writable) {
                ActionButton(R.drawable.ic_quote, "引用") { actions.quote(comment) }
                if (actions.isMine(comment)) {
                    ActionButton(UiR.drawable.ic_edit, "编辑") { actions.edit(comment) }
                } else {
                    ActionButton(UiR.drawable.ic_reply, "回复") { actions.reply(comment) }
                }
            }
        }
    }
}

/** 楼层底部的占位：右边三个带数字的表态按钮，有操作时（登录了）再加两个图标按钮，和真的按钮一样大 */
@Composable
internal fun FloorFootBone(withActions: Boolean) {
    val count = with(LocalDensity.current) { MaterialTheme.typography.labelSmall.fontSize.toDp() } * COUNT_BONE_CHARS
    Row(FOOT_MODIFIER, horizontalArrangement = Arrangement.End) {
        repeat(REACTIONS) { Bone(Modifier.padding(ACTION_PADDING).size(ACTION_ICON_SIZE + REACTION_GAP + count, ACTION_ICON_SIZE)) }
        if (withActions) repeat(ACTIONS) { Bone(Modifier.padding(ACTION_PADDING).size(ACTION_ICON_SIZE)) }
    }
}

/** 回复数：点击展开或收起回复列表 */
@Composable
private fun RepliesButton(row: FloorRow.Foot, onClick: () -> Unit) {
    val color = if (row.expanded) MaterialTheme.colorScheme.primary else actionColor()
    Row(
        Modifier.actionTarget(onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(painterResource(UiR.drawable.ic_comments), null, tint = color, modifier = Modifier.size(ACTION_ICON_SIZE))
        Text(compactCount(row.replyCount), style = MaterialTheme.typography.labelSmall, color = color, maxLines = 1)
        Icon(
            imageVector = if (row.expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
            contentDescription = if (row.expanded) "收起回复" else "展开回复",
            tint = color,
            modifier = Modifier.size(ACTION_ICON_SIZE),
        )
    }
}

/**
 * 表态按钮：没操作过时是灰色，操作过时图标线条和数字变红，和网页一样，站点收下的瞬间图标弹一下；
 * 发出去、站点还没回话时图标换成同色的小转圈，点了不起作用。没登录时 actions 为 null，只显示数字
 */
@Composable
private fun ReactionButton(
    @DrawableRes icon: Int,
    label: String,
    count: Int,
    active: Boolean,
    reaction: Reaction,
    comment: Comment,
    actions: FloorActions?,
) {
    val busy = actions?.reacting(comment, reaction) == true
    val pop = remember { Animatable(1f) }
    var wasActive by remember { mutableStateOf(active) }
    LaunchedEffect(active) {
        if (active && !wasActive) {
            pop.snapTo(POP_SCALE)
            pop.animateTo(1f, spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessMedium))
        }
        wasActive = active
    }
    val color = if (active) MaterialTheme.colorScheme.reacted else actionColor()
    Row(
        if (actions != null && !busy) Modifier.actionTarget { actions.react(comment, reaction) } else Modifier.padding(ACTION_PADDING),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(REACTION_GAP),
    ) {
        if (busy) {
            ArcSpinner(ACTION_ICON_SIZE, color, Modifier.semantics { contentDescription = label })
        } else {
            Icon(
                painter = painterResource(icon),
                contentDescription = label,
                tint = color,
                modifier = Modifier.size(ACTION_ICON_SIZE).graphicsLayer {
                    scaleX = pop.value
                    scaleY = pop.value
                },
            )
        }
        Text(compactCount(count), style = MaterialTheme.typography.labelSmall, color = color, maxLines = 1)
    }
}

/** 引用、回复这类没有状态的按钮 */
@Composable
private fun ActionButton(@DrawableRes icon: Int, label: String, onClick: () -> Unit) {
    Icon(
        painter = painterResource(icon),
        contentDescription = label,
        tint = actionColor(),
        modifier = Modifier.actionTarget(onClick).size(ACTION_ICON_SIZE),
    )
}

@Composable
private fun actionColor() = MaterialTheme.colorScheme.fadedText

/** 操作按钮的点击范围：看起来小，实际手指容易点中，按下时图标变淡 */
private fun Modifier.actionTarget(onClick: () -> Unit) =
    clickable(interactionSource = null, indication = PlainPress, role = Role.Button, onClick = onClick)
        .padding(ACTION_PADDING)
