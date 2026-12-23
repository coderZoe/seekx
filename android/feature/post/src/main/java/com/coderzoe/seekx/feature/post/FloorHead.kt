package com.coderzoe.seekx.feature.post

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.LevelTag
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.ReplyTag
import com.coderzoe.seekx.ui.ReplyTo
import com.coderzoe.seekx.ui.RoleMarks
import com.coderzoe.seekx.ui.TEXT_ANCHOR_SHAPE
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagSize
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.accentTile
import com.coderzoe.seekx.ui.fadedText
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.openUserOnClick
import com.coderzoe.seekx.ui.relativeTime
import com.coderzoe.seekx.ui.tangerineAccent
import kotlin.math.min

private val NAME_LINE_GAP = 4.dp

private val FLOOR_AVATAR = 40.dp

/** 楼层头部：左边是头像、作者、等级、时间，右边是回复标签和楼层号；hot 为 true 时名字后面加"热门"标签；等级查到时淡入，后面的标签跟着让开 */
@Composable
internal fun FloorHead(comment: Comment, context: ContentContext, hot: Boolean, levels: AuthorLevels) {
    val author = comment.author
    val level = author.user.uid?.let(levels::of)
    val scheme = MaterialTheme.colorScheme
    FloorHeadLayout(
        avatar = {
            Avatar(
                author.user.uid,
                FLOOR_AVATAR,
                Modifier.openUserOnClick(author.user.uid, author.user.name, context.openUser).border(1.dp, scheme.outlineVariant, CircleShape),
            )
        },
        name = {
            NameLine(
                name = {
                    Text(
                        text = nameOrUid(author.user.name, author.user.uid),
                        style = MaterialTheme.typography.titleSmall,
                        color = scheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.openUserOnClick(author.user.uid, author.user.name, context.openUser, TEXT_ANCHOR_SHAPE),
                    )
                },
                level = { AnimatedVisibility(level != null) { level?.let { LevelTag(it, TagSize.Compact, solid = true) } } },
                tags = {
                    if (author.isOp || author.roles.isNotEmpty() || comment.pinned || hot) {
                        Row(
                            Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(NAME_LINE_GAP),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            if (author.isOp) Tag("楼主", color = scheme.onPrimaryContainer, background = scheme.primaryContainer, size = TagSize.Compact)
                            if (comment.pinned) Tag("置顶", color = scheme.onTertiaryContainer, background = scheme.tertiaryContainer, size = TagSize.Compact)
                            if (hot) Tag("热门", color = scheme.tangerineAccent, background = scheme.accentTile(scheme.tangerineAccent), size = TagSize.Compact)
                            RoleMarks(author.roles, TagSize.Compact)
                        }
                    }
                },
            )
        },
        meta = { MetaText(listOfNotNull(relativeTime(comment.createdAt), "已编辑".takeIf { comment.editedAt != null }).joinToString(" · ")) },
        trailing = {
            val targets = comment.body.replyTargets
            if (targets.isNotEmpty()) {
                Spacer(Modifier.width(8.dp))
                ReplyTag(targets.map { ReplyTo(context.uids[it.name], it.floor) }, onOpen = context.openFloor)
            }
        },
        floor = {
            Text(
                text = "#${comment.floor}",
                style = MaterialTheme.typography.labelSmall,
                color = scheme.fadedText,
                maxLines = 1,
            )
        },
    )
}

/** 楼层头部的占位，和真的头部用同样的排版 */
@Composable
internal fun FloorHeadBone() {
    val type = MaterialTheme.typography
    FloorHeadLayout(
        avatar = { AvatarBone(FLOOR_AVATAR) },
        name = { TextBone(type.titleSmall, Modifier.width(72.dp)) },
        meta = { TextBone(type.bodySmall, Modifier.width(96.dp)) },
        trailing = {},
        floor = { TextBone(type.labelSmall, Modifier.width(20.dp)) },
    )
}

/** 楼层头部名字那一行：名字、等级固定，后面其余的标签排在一排里左右滑，名字只有自己都放不下时才截短，整行不超出给它的宽度 */
@Composable
private fun NameLine(name: @Composable () -> Unit, level: @Composable () -> Unit, tags: @Composable () -> Unit) {
    Layout(contents = listOf(name, level, tags), modifier = Modifier.clipToBounds()) { (nameParts, levelParts, tagParts), constraints ->
        val gap = NAME_LINE_GAP.roundToPx()
        val levelPlaced = levelParts.map { it.measure(Constraints()) }.filter { it.width > 0 }
        val tagsPart = tagParts.firstOrNull()
        val nameWanted = nameParts.sumOf { it.maxIntrinsicWidth(constraints.maxHeight) }
        val tagsWanted = tagsPart?.maxIntrinsicWidth(constraints.maxHeight) ?: 0
        val gaps = gap * (levelPlaced.size + if (tagsPart != null) 1 else 0)
        val room = (constraints.maxWidth - levelPlaced.sumOf { it.width } - gaps).coerceAtLeast(0)
        val nameWidth = min(nameWanted, room)
        val namePlaced = nameParts.map { it.measure(Constraints(maxWidth = nameWidth)) }
        val tagsPlaced = tagsPart?.measure(Constraints(maxWidth = min(tagsWanted, room - nameWidth).coerceAtLeast(0)))
        val placed = namePlaced + levelPlaced + listOfNotNull(tagsPlaced)
        val height = placed.maxOfOrNull { it.height } ?: 0
        layout(min(constraints.maxWidth, placed.sumOf { it.width } + gap * (placed.size - 1).coerceAtLeast(0)), height) {
            var x = 0
            placed.forEach { item ->
                item.place(x, (height - item.height) / 2)
                x += item.width + gap
            }
        }
    }
}

/** 楼层头部的排版：头像，右边上下两行，再往右是 trailing 和楼层号。真的楼层和占位共用 */
@Composable
private fun FloorHeadLayout(
    avatar: @Composable () -> Unit,
    name: @Composable () -> Unit,
    meta: @Composable () -> Unit,
    trailing: @Composable RowScope.() -> Unit,
    floor: @Composable () -> Unit,
) {
    Row(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        avatar()
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            name()
            meta()
        }
        trailing()
        Spacer(Modifier.width(10.dp))
        floor()
    }
}
