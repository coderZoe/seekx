package com.coderzoe.seekx.feature.post

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.FlowRowScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Stable
import androidx.compose.runtime.State
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.data.LevelRange
import com.coderzoe.seekx.data.MemberLevels
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.AvatarBone
import com.coderzoe.seekx.ui.CollectionCount
import com.coderzoe.seekx.ui.CommentCount
import com.coderzoe.seekx.ui.ContentContext
import com.coderzoe.seekx.ui.LevelTag
import com.coderzoe.seekx.ui.MetaText
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.PostMarks
import com.coderzoe.seekx.ui.ReplyTag
import com.coderzoe.seekx.ui.ReplyTo
import com.coderzoe.seekx.ui.RoleMarks
import com.coderzoe.seekx.ui.TEXT_ANCHOR_SHAPE
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagBone
import com.coderzoe.seekx.ui.TagSize
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.ViewCount
import com.coderzoe.seekx.ui.accentTile
import com.coderzoe.seekx.ui.awardSeal
import com.coderzoe.seekx.ui.cautionTile
import com.coderzoe.seekx.ui.fadedText
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.onCautionTile
import com.coderzoe.seekx.ui.openUserOnClick
import com.coderzoe.seekx.ui.relativeTime
import com.coderzoe.seekx.ui.seal
import com.coderzoe.seekx.ui.sectionBand
import com.coderzoe.seekx.ui.tangerineAccent
import kotlin.math.min
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.flow.Flow

private val NAME_LINE_GAP = 4.dp

private val FLOOR_AVATAR = 40.dp

/** 标题占位第二行的长度 */
private const val TITLE_TAIL = 0.5f
private val SECTION_TITLE_PADDING = PaddingValues(start = 16.dp, top = 14.dp, end = 16.dp, bottom = 2.dp)
private val SECTION_BAND = 8.dp
private val FLAME_SIZE = 17.dp
private val ALERT_SHAPE = RoundedCornerShape(12.dp)
private val TITLE_TOP = 8.dp
private val TITLE_META_GAP = 10.dp
private val SEAL_SIZE = 62.dp
private val SEAL_TOP = 10.dp
private val SEAL_END = 12.dp
private val SEAL_OUTER_LINE = 2.dp
private val SEAL_INNER_LINE = 1.dp
private val SEAL_RING_GAP = 3.dp
private const val SEAL_TILT = -16f

/** 精品帖的标题右边给印章让出的地方，从屏幕右边算 */
private val SEAL_ROOM = 72.dp

/** 标题区：标题，下面是分区、精品只读等级标记和计数；精品帖右上方盖一枚印章 */
@Composable
internal fun PostTitle(row: PostRow.Title) {
    PostTitleLayout(title = { TitleOrBone(row.title) }, sealed = row.award) {
        row.categoryName?.let { Tag(it) }
        PostMarks(row.award, row.locked, row.readLimit)
        row.views?.let { ViewCount(it) }
        row.comments?.let { CommentCount(it) }
        CollectionCount(row.collections)
    }
}

/** 标题区的占位：分区和计数还没取到。标题从列表点进来时已经知道，直接显示；点链接进来时还不知道（为 null），也是灰块 */
@Composable
internal fun PostTitleBone(title: String?) {
    val meta = MaterialTheme.typography.bodySmall
    PostTitleLayout(title = { TitleOrBone(title) }) {
        TagBone(30.dp)
        TextBone(meta, Modifier.width(40.dp))
        TextBone(meta, Modifier.width(30.dp))
        TextBone(meta, Modifier.width(26.dp))
    }
}

/** 标题区的排版：标题，下面一行分区、标记和计数，放不下时换行；sealed 为 true 时右上方盖一枚精品印章，标题右边给它让出地方 */
@Composable
private fun PostTitleLayout(title: @Composable () -> Unit, sealed: Boolean = false, meta: @Composable FlowRowScope.() -> Unit) {
    Box(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(start = 16.dp, top = TITLE_TOP, end = 16.dp)) {
            Box(if (sealed) Modifier.padding(end = SEAL_ROOM - 16.dp).heightIn(min = SEAL_TOP + SEAL_SIZE - TITLE_TOP - TITLE_META_GAP) else Modifier) { title() }
            Spacer(Modifier.height(TITLE_META_GAP))
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
                itemVerticalAlignment = Alignment.CenterVertically,
                content = meta,
            )
        }
        if (sealed) AwardSeal(Modifier.align(Alignment.TopEnd).padding(top = SEAL_TOP, end = SEAL_END))
    }
}

/** 精品帖标题旁的印章：斜着的圆形双线框，里面写"精品"，带一点透明。下面已经有"精品"标签，读屏时跳过它 */
@Composable
private fun AwardSeal(modifier: Modifier) {
    val color = MaterialTheme.colorScheme.awardSeal
    Box(
        modifier
            .size(SEAL_SIZE)
            .clearAndSetSemantics {}
            .graphicsLayer { rotationZ = SEAL_TILT }
            .drawBehind {
                val outer = SEAL_OUTER_LINE.toPx()
                val inner = SEAL_INNER_LINE.toPx()
                val radius = size.minDimension / 2
                drawCircle(color, radius = radius - outer / 2, style = Stroke(outer))
                drawCircle(color, radius = radius - outer - SEAL_RING_GAP.toPx() - inner / 2, style = Stroke(inner))
            },
        contentAlignment = Alignment.Center,
    ) {
        Text("精品", style = MaterialTheme.typography.seal, color = color)
    }
}

/** 帖子标题，还不知道（为 null）时是两行灰块 */
@Composable
private fun TitleOrBone(title: String?) {
    val style = MaterialTheme.typography.headlineSmall
    if (title != null) {
        Text(text = title, style = style, fontWeight = FontWeight.SemiBold)
    } else {
        Column {
            TextBone(style, Modifier.fillMaxWidth())
            TextBone(style, Modifier.fillMaxWidth(TITLE_TAIL))
        }
    }
}

/** 热门回复的小标题：火焰图标加文字，都用热门的颜色 */
@Composable
internal fun HotTitle() {
    val accent = MaterialTheme.colorScheme.tangerineAccent
    Row(Modifier.fillMaxWidth().padding(SECTION_TITLE_PADDING), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(R.drawable.ic_flame), contentDescription = null, tint = accent, modifier = Modifier.size(FLAME_SIZE))
        Spacer(Modifier.width(6.dp))
        Text("热门回复", style = MaterialTheme.typography.titleMedium, color = accent)
    }
}

/** 楼层列表上面的小标题，上面一道色带和前面隔开，后面跟回复数（不知道时不写）。平常是"全部回复"，只看楼主时是"楼主的回复" */
@Composable
internal fun AllTitle(text: String, count: Int?) {
    val scheme = MaterialTheme.colorScheme
    Column(Modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().height(SECTION_BAND).background(scheme.sectionBand))
        Row(Modifier.padding(SECTION_TITLE_PADDING), verticalAlignment = Alignment.CenterVertically) {
            Text(text, style = MaterialTheme.typography.titleMedium)
            if (count != null) {
                Spacer(Modifier.width(6.dp))
                Text("$count", style = MaterialTheme.typography.bodySmall, color = scheme.outline)
            }
        }
    }
}

/** 楼层作者的等级：[of] 读查到的等级（是状态，查到时跟着重画），[show] 在楼层列表显示期间一直挂着，ranges 是屏幕上的和快要看到的作者；shown 是设置里的"楼层作者的等级"，关着时不查也不显示 */
@Stable
internal class AuthorLevels(private val known: State<Map<Long, Int>>, private val levels: MemberLevels, private val shown: Boolean) {
    /** 这个人的等级，查到了才有；设置里关掉了等级时一律为 null */
    fun of(uid: Long): Int? = if (shown) known.value[uid] else null

    /** 按屏幕上的楼层查等级；设置里关掉了等级时不查 */
    suspend fun show(ranges: Flow<LevelRange>): Nothing = if (shown) levels.show(ranges) else awaitCancellation()
}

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

/** 一层楼的占位：头部、几行正文、底部按钮，和真的楼层用同样的排版。lines 是每行正文的长度，withActions 见 [FloorFootBone] */
@Composable
internal fun FloorBone(lines: List<Float>, withActions: Boolean) {
    val type = MaterialTheme.typography
    Column(Modifier.padding(horizontal = 16.dp)) {
        FloorHeadLayout(
            avatar = { AvatarBone(FLOOR_AVATAR) },
            name = { TextBone(type.titleSmall, Modifier.width(72.dp)) },
            meta = { TextBone(type.bodySmall, Modifier.width(96.dp)) },
            trailing = {},
            floor = { TextBone(type.labelSmall, Modifier.width(20.dp)) },
        )
        lines.forEach { TextBone(type.bodyMedium, Modifier.fillMaxWidth(it)) }
        FloorFootBone(withActions)
    }
    FloorDivider()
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

/** 楼层之间的分隔线，贯穿整个屏幕 */
@Composable
internal fun FloorDivider() {
    HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.hairline)
}

/** 一楼正文下面的交易风险提醒：淡黄底，文字是网页上的原文，不折叠。点叉号关掉，这次打开不再显示 */
@Composable
internal fun RiskAlertCard(text: String, onDismiss: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(Modifier.padding(top = 12.dp).fillMaxWidth().background(scheme.cautionTile, ALERT_SHAPE).padding(start = 12.dp, end = 2.dp)) {
        CompositionLocalProvider(LocalContentColor provides scheme.onCautionTile) {
            Icon(Icons.Filled.Warning, contentDescription = null, modifier = Modifier.padding(top = 12.dp).size(16.dp))
            Spacer(Modifier.width(8.dp))
            Text(text, style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f).padding(vertical = 10.dp))
            PlainIconButton(onClick = onDismiss, modifier = Modifier.align(Alignment.CenterVertically).size(36.dp)) {
                Icon(Icons.Filled.Close, contentDescription = "关闭提醒", modifier = Modifier.size(16.dp))
            }
        }
    }
}
