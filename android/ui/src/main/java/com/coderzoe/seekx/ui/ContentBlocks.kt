package com.coderzoe.seekx.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import coil3.compose.LocalPlatformContext
import coil3.request.ImageRequest
import coil3.size.Dimension
import coil3.size.Precision
import coil3.size.Size as DecodeSize
import com.coderzoe.seekx.core.AlertFold
import com.coderzoe.seekx.core.AlertKind
import com.coderzoe.seekx.core.Block
import com.coderzoe.seekx.core.LotteryDraw
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.ReceiveCode
import com.coderzoe.seekx.core.SiteLink


/** h1 到 h6 的字号和行高，照网页正文的样式，字号按正文字号的倍数存 */
private val HEADING_SCALE = floatArrayOf(2f, 17f / 14, 16f / 14, 1.1f, 1f, 0.67f)
private val HEADING_LINE_HEIGHT = floatArrayOf(1.5f, 1.5f, 1.25f, 1.25f, 1.25f, 1.25f)

/** 网页给每级标题上下各留 5px */
private val HEADING_MARGIN = 5.dp

private val PARAGRAPH_MARGIN = 7.dp
private val BLOCK_MARGIN = 8.dp
private val DIVIDER_MARGIN = 12.dp
private val LIST_MARGIN = 14.dp
private val LIST_INDENT = 35.dp
private val QUOTE_BAR_WIDTH = 4.dp
private val QUOTE_SHAPE = RoundedCornerShape(topEnd = 4.dp, bottomEnd = 4.dp)
internal val BOX_SHAPE = RoundedCornerShape(8.dp)
private val IMAGE_PLACEHOLDER_HEIGHT = 180.dp
private val TABLE_MIN_CELL_WIDTH = 120.dp
private const val QUOTE_PREVIEW_LINES = 3

/** 提示块左边竖条的宽度和右边的圆角，照网页 */
private val ALERT_BAR_WIDTH = 3.dp
private val ALERT_SHAPE = RoundedCornerShape(topEnd = 8.dp, bottomEnd = 8.dp)
private val ALERT_ICON_SIZE = 16.dp
private val FOLD_SHAPE = RoundedCornerShape(12.dp)

/** 标签页选中的标签下面那道主色短线 */
private val TAB_MARK_WIDTH = 18.dp
private val TAB_MARK_HEIGHT = 3.dp

/** 折叠块标题前的小三角 */
private val DISCLOSURE_WIDTH = 6.4.dp
private val DISCLOSURE_HEIGHT = 8.dp

/** 正文内容能做的事：打开链接、楼层、图片和用户卡片，给出提示，画投票和收款码；不提供的点了没反应，openUser 不提供时头像和 @ 不能点 */
data class ContentContext(
    val openFloor: (floor: Int) -> Unit = {},
    val openPost: (PostTarget) -> Unit = {},
    val openChat: (uid: Long) -> Unit = {},
    val openLottery: (LotteryDraw) -> Unit = {},
    val openProfile: ((uid: Long) -> Unit)? = null,
    val openOutside: (url: String) -> Unit = {},
    val openImage: (url: String) -> Unit = {},
    val toast: (Toast) -> Unit = {},
    val uids: Map<String, Long> = emptyMap(),
    val imageSizes: ImageSizes = ImageSizes(),
    val vote: (@Composable (id: Long) -> Unit)? = null,
    val receive: (@Composable (code: ReceiveCode) -> Unit)? = null,
    val openUser: ((uid: Long?, name: String?, anchor: CardAnchor?) -> Unit)? = null,
) {
    /** 点了正文里的链接，anchor 是被点的那一块 */
    fun openLink(url: String, anchor: CardAnchor?) {
        when (val link = NodeSeek.siteLink(url)) {
            is SiteLink.Post -> openPost(PostTarget(link.postId, floor = link.floor))
            is SiteLink.Chat -> openChat(link.uid)
            is SiteLink.Lottery -> openLottery(link.draw)
            is SiteLink.Member -> when {
                openUser != null -> openUser.invoke(link.uid, null, anchor)
                openProfile != null -> openProfile.invoke(link.uid)
                else -> openOutside(url)
            }
            is SiteLink.Outside -> openOutside(url)
        }
    }
}

/** 一块内容，trimTop 和 trimBottom 去掉紧贴楼层或容器边缘那一侧的间距 */
@Composable
fun ContentBlock(
    block: Block,
    context: ContentContext,
    trimTop: Boolean = false,
    trimBottom: Boolean = false,
    targets: List<Int> = emptyList(),
) {
    val margin = block.margin()
    val modifier = Modifier.padding(top = if (trimTop) 0.dp else margin, bottom = if (trimBottom) 0.dp else margin)
    when (block) {
        is Block.Paragraph -> RichText(block.inlines, bodyStyle(), context, modifier, targets, selectable = true)
        is Block.Heading -> RichText(block.inlines, headingStyle(block.level), context, modifier, selectable = true)
        is Block.Bullets -> BulletList(block, context, modifier)
        is Block.Quote -> PlainQuote(block, context, modifier)
        is Block.FloorQuote -> FloorQuoteCard(block, context, modifier)
        is Block.Code -> CodeBlock(block, context.toast, modifier)
        is Block.Image -> ContentImage(block, context, modifier)
        is Block.Table -> ContentTable(block, context, modifier)
        is Block.Tabs -> ContentTabs(block, context, modifier)
        is Block.Alert -> ContentAlert(block, context, modifier)
        is Block.Details -> ContentDetails(block, context, modifier)
        Block.Divider -> HorizontalDivider(modifier, color = MaterialTheme.colorScheme.hairline)
        is Block.Vote -> Box(modifier.fillMaxWidth()) {
            val vote = context.vote
            if (vote != null) vote(block.id) else MetaText("投票 ${NodeSeek.voteLink(block.id)}")
        }
        is Block.Receive -> Box(modifier.fillMaxWidth()) {
            val receive = context.receive
            if (receive != null) receive(block.code) else ReceiveCard(block.code, stats = null, statsShown = false, onPay = null)
        }
    }
}

/** 分别回复多层时，开头不是段落的那一段前面单独一行标出回复的楼层，上下留和段落一样的间距 */
@Composable
fun ReplyMarks(targets: List<Int>, context: ContentContext, trimTop: Boolean = false) {
    RichText(emptyList(), bodyStyle(), context, Modifier.padding(top = if (trimTop) 0.dp else PARAGRAPH_MARGIN, bottom = PARAGRAPH_MARGIN), targets)
}

private fun Block.margin(): Dp = when (this) {
    is Block.Paragraph -> PARAGRAPH_MARGIN
    is Block.Heading -> HEADING_MARGIN
    is Block.Bullets -> LIST_MARGIN
    Block.Divider -> DIVIDER_MARGIN
    else -> BLOCK_MARGIN
}

@Composable
private fun bodyStyle() = LocalTextStyle.current.merge(MaterialTheme.typography.bodyMedium)

@Composable
private fun headingStyle(level: Int): TextStyle {
    val size = MaterialTheme.typography.bodyMedium.fontSize * HEADING_SCALE[level - 1]
    return bodyStyle().copy(fontSize = size, lineHeight = size * HEADING_LINE_HEIGHT[level - 1], fontWeight = FontWeight.Bold)
}

@Composable
private fun Blocks(blocks: List<Block>, context: ContentContext, modifier: Modifier = Modifier) {
    Column(modifier) {
        blocks.forEachIndexed { index, block ->
            ContentBlock(block, context, trimTop = index == 0, trimBottom = index == blocks.lastIndex)
        }
    }
}

@Composable
private fun BulletList(list: Block.Bullets, context: ContentContext, modifier: Modifier) {
    Column(modifier) {
        list.items.forEachIndexed { index, item ->
            Row(Modifier.padding(vertical = 4.dp)) {
                Box(Modifier.width(LIST_INDENT).padding(end = 8.dp), contentAlignment = Alignment.TopEnd) {
                    // 序号太长放不下时往左伸，不折行，和网页一样
                    Text(list.start?.let { "${it + index}." } ?: "•", style = bodyStyle(), softWrap = false, modifier = Modifier.wrapContentWidth(Alignment.End, unbounded = true))
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    item.forEach { ContentBlock(it, context, trimTop = true, trimBottom = true) }
                }
            }
        }
    }
}

/** 引用的外观：左边一道竖条，浅色背景 */
@Composable
private fun Modifier.quoteBox(): Modifier {
    val bar = MaterialTheme.colorScheme.outline
    return background(MaterialTheme.colorScheme.softFill, QUOTE_SHAPE)
        .drawBehind { drawRect(bar, size = Size(QUOTE_BAR_WIDTH.toPx(), size.height)) }
}

@Composable
private fun PlainQuote(quote: Block.Quote, context: ContentContext, modifier: Modifier) {
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurfaceVariant) {
        Blocks(quote.blocks, context, modifier.fillMaxWidth().quoteBox().padding(horizontal = 12.dp, vertical = 8.dp))
    }
}

/** 楼层引用的卡片：头像、名字、#楼层、时间和几行原文，点了跳到那一层；trailing 放在时间后面；头部排不进一行时，时间和 trailing 换到下一行靠右 */
@Composable
fun FloorQuoteCard(quote: Block.FloorQuote, context: ContentContext, modifier: Modifier = Modifier, trailing: (@Composable () -> Unit)? = null) {
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        modifier
            .fillMaxWidth()
            .quoteBox()
            .clickable { context.openFloor(quote.floor) }
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        SplitRow(
            gap = 6.dp,
            leading = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(context.uids[quote.name], 24.dp, Modifier.openUserOnClick(context.uids[quote.name], quote.name, context.openUser))
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = quote.name,
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = FontWeight.Medium,
                        color = muted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Spacer(Modifier.width(6.dp))
                    MetaText("#${quote.floor}")
                }
            },
            trailing = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    MetaText(quote.time)
                    trailing?.invoke()
                }
            },
        )
        if (quote.preview.isNotEmpty()) {
            Spacer(Modifier.height(4.dp))
            CompositionLocalProvider(LocalContentColor provides muted) {
                RichText(inlines = quote.preview, style = bodyStyle(), context = context, maxLines = QUOTE_PREVIEW_LINES)
            }
        }
    }
}

/** 正文图片：按原始宽度显示，超过屏幕时缩到屏幕宽，记下尺寸，图片到之前是呼吸的占位；解码按窗口宽度定大小，只缩不放 */
@Composable
private fun ContentImage(image: Block.Image, context: ContentContext, modifier: Modifier) {
    val size = context.imageSizes[image.url]
    val platformContext = LocalPlatformContext.current
    val windowWidth = LocalWindowInfo.current.containerSize.width.coerceAtLeast(1)
    val request = remember(image.url, windowWidth) {
        ImageRequest.Builder(platformContext)
            .data(image.url)
            .size(DecodeSize(Dimension(windowWidth), Dimension.Undefined))
            .precision(Precision.INEXACT)
            .build()
    }
    var failed by remember(image.url) { mutableStateOf(false) }
    var loading by remember(image.url) { mutableStateOf(true) }
    val sizing = size?.let { Modifier.widthIn(max = it.width.dp).fillMaxWidth().aspectRatio(it.width.toFloat() / it.height) }
        ?: Modifier.fillMaxWidth().height(IMAGE_PLACEHOLDER_HEIGHT)
    Box(
        modifier
            .then(sizing)
            .clip(BOX_SHAPE)
            .background(MaterialTheme.colorScheme.softFill)
            .clickable { context.openImage(image.url) },
        contentAlignment = Alignment.Center,
    ) {
        if (loading) Skeleton { Bone(Modifier.matchParentSize(), RectangleShape) }
        AsyncImage(
            model = request,
            contentDescription = image.alt,
            contentScale = ContentScale.Fit,
            onLoading = { loading = true },
            onSuccess = { state ->
                loading = false
                val loaded = state.result.image
                if (loaded.width > 0 && loaded.height > 0) {
                    context.imageSizes.record(image.url, IntSize(loaded.width, loaded.height))
                }
            },
            onError = {
                loading = false
                failed = true
            },
            modifier = Modifier.fillMaxWidth(),
        )
        if (failed) MetaText("图片加载失败")
    }
}

/** 表格：列少时平分宽度，列多时横向滚动 */
@Composable
private fun ContentTable(table: Block.Table, context: ContentContext, modifier: Modifier) {
    val line = MaterialTheme.colorScheme.hairline
    val header = MaterialTheme.colorScheme.fill
    val columns = table.rows.maxOfOrNull { it.size } ?: 0
    if (columns == 0) return
    BoxWithConstraints(modifier.fillMaxWidth().clip(BOX_SHAPE).border(1.dp, line, BOX_SHAPE)) {
        val cellWidth = maxOf(TABLE_MIN_CELL_WIDTH, maxWidth / columns)
        Column(Modifier.horizontalScroll(rememberScrollState())) {
            table.rows.forEachIndexed { rowIndex, row ->
                if (rowIndex > 0) HorizontalDivider(Modifier.width(cellWidth * columns), color = line)
                Row(Modifier.height(IntrinsicSize.Min)) {
                    row.forEachIndexed { cellIndex, cell ->
                        if (cellIndex > 0) VerticalDivider(color = line)
                        val weight = if (cell.header) FontWeight.SemiBold else null
                        val background = if (cell.header) header else Color.Transparent
                        ProvideTextStyle(LocalTextStyle.current.copy(fontWeight = weight)) {
                            Blocks(cell.blocks, context, Modifier.width(cellWidth).fillMaxHeight().background(background).padding(8.dp))
                        }
                    }
                }
            }
        }
    }
}

/** 提示块：左边一道类型色的竖条，同色的淡底，标题行是类型图标和站点给的标题；能折叠的点标题行展开、收起 */
@Composable
private fun ContentAlert(alert: Block.Alert, context: ContentContext, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    val accent = scheme.alertAccent(alert.kind)
    val foldable = alert.fold != AlertFold.Fixed
    var open by rememberSaveable { mutableStateOf(alert.fold != AlertFold.Closed) }
    Column(
        modifier
            .fillMaxWidth()
            .background(scheme.alertFill(alert.kind), ALERT_SHAPE)
            .drawBehind { drawRect(accent, size = Size(ALERT_BAR_WIDTH.toPx(), size.height)) }
            .padding(start = ALERT_BAR_WIDTH + 12.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .then(if (foldable) Modifier.clickable(onClickLabel = if (open) "收起" else "展开", interactionSource = null, indication = PlainPress) { open = !open } else Modifier),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(painterResource(alert.kind.icon), contentDescription = null, tint = accent, modifier = Modifier.size(ALERT_ICON_SIZE))
            Spacer(Modifier.width(7.dp))
            Text(alert.title, style = MaterialTheme.typography.titleSmall, color = accent, modifier = Modifier.weight(1f))
            if (foldable) {
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp).rotate(if (open) 90f else 0f))
            }
        }
        if (open) Blocks(alert.blocks, context, Modifier.padding(top = 6.dp))
    }
}

/** 折叠块：灰底圆角，标题前一个小三角，点标题展开，三角转向下，标题下面一道细线隔开内容 */
@Composable
private fun ContentDetails(details: Block.Details, context: ContentContext, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    var open by rememberSaveable { mutableStateOf(details.open) }
    Column(modifier.fillMaxWidth().background(scheme.fill, FOLD_SHAPE).padding(horizontal = 12.dp, vertical = 11.dp)) {
        Row(
            Modifier.fillMaxWidth().clickable(onClickLabel = if (open) "收起" else "展开", interactionSource = null, indication = PlainPress) { open = !open },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                painterResource(R.drawable.ic_disclosure),
                contentDescription = null,
                tint = scheme.onSurfaceVariant,
                modifier = Modifier.size(DISCLOSURE_WIDTH, DISCLOSURE_HEIGHT).rotate(if (open) 90f else 0f),
            )
            Spacer(Modifier.width(7.dp))
            Text(details.summary, style = bodyStyle().copy(fontWeight = FontWeight.Medium))
        }
        if (open) {
            HorizontalDivider(Modifier.padding(top = 10.dp, bottom = 9.dp), color = scheme.hairline)
            Blocks(details.blocks, context)
        }
    }
}

/** 提示块类型的图标，和网页的一样（GitHub Octicons） */
@get:DrawableRes
val AlertKind.icon: Int
    get() = when (this) {
        AlertKind.Note -> R.drawable.ic_alert_note
        AlertKind.Tip -> R.drawable.ic_alert_tip
        AlertKind.Important -> R.drawable.ic_alert_important
        AlertKind.Warning -> R.drawable.ic_alert_warning
        AlertKind.Caution -> R.drawable.ic_alert_caution
    }

/** 标签页：灰底圆角块，上面一排标签放不下时左右滑，选中的加粗、下面一道主色短线，标签和内容之间一道细线 */
@Composable
private fun ContentTabs(block: Block.Tabs, context: ContentContext, modifier: Modifier) {
    val scheme = MaterialTheme.colorScheme
    var selected by rememberSaveable { mutableIntStateOf(0) }
    Column(modifier.fillMaxWidth().background(scheme.fill, FOLD_SHAPE)) {
        Row(
            Modifier
                .fillMaxWidth()
                .drawBehind { drawRect(scheme.hairline, topLeft = Offset(0f, size.height - 1.dp.toPx()), size = Size(size.width, 1.dp.toPx())) }
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 6.dp),
        ) {
            block.tabs.forEachIndexed { index, tab -> TabTitle(tab.title, index == selected) { selected = index } }
        }
        block.tabs.getOrNull(selected)?.let { Blocks(it.blocks, context, Modifier.padding(start = 12.dp, end = 12.dp, top = 10.dp, bottom = 12.dp)) }
    }
}

/** 标签页上的一个标签：选中的字加粗，底边一道主色短线压在下面那道细线上 */
@Composable
private fun TabTitle(title: String, selected: Boolean, onSelect: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Text(
        text = title,
        style = MaterialTheme.typography.labelLarge,
        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
        color = if (selected) scheme.onSurface else scheme.onSurfaceVariant,
        maxLines = 1,
        modifier = Modifier
            .selectable(selected = selected, role = Role.Tab, interactionSource = null, indication = null, onClick = onSelect)
            .drawBehind {
                if (selected) {
                    val width = TAB_MARK_WIDTH.toPx()
                    val height = TAB_MARK_HEIGHT.toPx()
                    drawRoundRect(
                        color = scheme.primary,
                        topLeft = Offset((size.width - width) / 2, size.height - height),
                        size = Size(width, height),
                        cornerRadius = CornerRadius(height / 2),
                    )
                }
            }
            .padding(horizontal = 8.dp, vertical = 10.dp),
    )
}
