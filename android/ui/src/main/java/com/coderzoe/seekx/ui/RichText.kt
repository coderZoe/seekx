package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionOnScreen
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.isSpecified
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.compose.LocalPlatformContext
import coil3.request.ImageRequest
import coil3.size.Size as ImageSize
import com.coderzoe.seekx.core.Inline
import kotlin.math.ceil

/** 表情按原图的比例和大小显示，最长的一边不超过这个值。网页最大到 100，按字号显示又太小 */
private val STICKER_MAX = 64.dp

/** 行高是最小值，一行里有比它高的表情时这一行跟着变高；嵌了东西的行要单独成段（[separateEmbedLines]） */
private val LINE_HEIGHT_AT_LEAST = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None, LineHeightStyle.Mode.Minimum)

/** 行内代码的标记，挂在文字上，文字拆段时跟着走 */
private const val CODE_TAG = "code"
private val MARK_SIZE = 12.sp
private val INLINE_CODE_SIZE = 0.85.em
private val INLINE_CODE_RADIUS = 3.dp
private val INLINE_CODE_LINE_INSET = 2.dp

/** 行内代码两边留的空，背景画在这个范围内 */
private const val INLINE_CODE_PAD = ' '

/** 拼好的文字和嵌在里面的东西（表情、回复标签），它们在文字里的位置记在文字的标记上，key 是标记的内容 */
private class Rich(val text: AnnotatedString, val embeds: Map<String, InlineTextContent>)

/** 段落文字：链接和楼层号可点，表情和预览里的回复标签嵌在文字里，行内代码带圆角背景，targets 是开头的"→ #N"标记；selectable 为 true 时放在选字区域（[SelectableArea]）里能长按选字；linkColor 是链接、@名字和楼层号的颜色，超过 maxLines 时按 overflow 收尾 */
@Composable
fun RichText(
    inlines: List<Inline>,
    style: TextStyle,
    context: ContentContext,
    modifier: Modifier = Modifier,
    targets: List<Int> = emptyList(),
    maxLines: Int = Int.MAX_VALUE,
    selectable: Boolean = false,
    linkColor: Color = MaterialTheme.colorScheme.primary,
    overflow: TextOverflow = TextOverflow.Ellipsis,
) {
    val scheme = MaterialTheme.colorScheme
    val density = LocalDensity.current
    val stickerSizes = inlines.filterIsInstance<Inline.Sticker>().associate { it.url to context.imageSizes[it.url] }
    val replyTags = if (inlines.any { it is Inline.Reply }) rememberReplyTagSizing() else null
    val anchors = remember { LinkAnchors() }
    val rich = remember(inlines, targets, scheme, linkColor, context, stickerSizes, density, replyTags) {
        build(inlines, targets, scheme, linkColor, context, StickerSizing(stickerSizes, density, context.imageSizes::record), replyTags, anchors)
    }
    val textStyle = style.copy(lineHeightStyle = LINE_HEIGHT_AT_LEAST)
    val codeBackground = scheme.surfaceContainerHigh
    if (rich.embeds.isEmpty()) {
        LaidOutText(ShownText.same(rich.text), rich.embeds, textStyle, maxLines, overflow, codeBackground, selectable, anchors, modifier)
        return
    }
    val measurer = rememberTextMeasurer()
    val measurePolicy = remember(rich, textStyle, maxLines, measurer) { EmbedTextLayout(rich, measurer, textStyle, maxLines) }
    Layout(
        content = {
            BoxWithConstraints {
                val width = constraints.maxWidth
                val shown = remember(rich, textStyle, width, maxLines) {
                    if (constraints.hasBoundedWidth) separateEmbedLines(rich, measurer, textStyle, width, maxLines) else ShownText.same(rich.text)
                }
                LaidOutText(shown, rich.embeds, textStyle, maxLines, overflow, codeBackground, selectable, anchors, Modifier)
            }
        },
        modifier = modifier,
        measurePolicy = measurePolicy,
    )
}

/** 嵌了东西的文字的固有尺寸测量：按同样的拆法量出宽高 */
private class EmbedTextLayout(
    private val rich: Rich,
    private val measurer: TextMeasurer,
    private val style: TextStyle,
    private val maxLines: Int,
) : MeasurePolicy {
    override fun MeasureScope.measure(measurables: List<Measurable>, constraints: Constraints): MeasureResult {
        val placeable = measurables.single().measure(constraints)
        return layout(placeable.width, placeable.height) { placeable.place(0, 0) }
    }

    override fun IntrinsicMeasureScope.minIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int =
        ceil(unbounded().multiParagraph.intrinsics.minIntrinsicWidth).toInt()

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int =
        ceil(unbounded().multiParagraph.intrinsics.maxIntrinsicWidth).toInt()

    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int = heightAt(width)

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int = heightAt(width)

    private fun unbounded() = measurer.measure(rich.text, style, maxLines = maxLines, placeholders = embedPlaceholders(rich.text, rich.embeds))

    private fun heightAt(width: Int): Int {
        if (width == Constraints.Infinity) return unbounded().size.height
        val text = separateEmbedLines(rich, measurer, style, width, maxLines).text
        val layout = measurer.measure(
            text,
            style,
            maxLines = maxLines,
            placeholders = embedPlaceholders(text, rich.embeds),
            constraints = Constraints(maxWidth = width),
        )
        return layout.size.height
    }
}

/** 文字里每个嵌进去的东西的占位，按标记找到位置 */
private fun embedPlaceholders(text: AnnotatedString, embeds: Map<String, InlineTextContent>): List<AnnotatedString.Range<Placeholder>> =
    text.getStringAnnotations(0, text.length).mapNotNull { mark ->
        embeds[mark.item]?.let { AnnotatedString.Range(it.placeholder, mark.start, mark.end) }
    }

@Composable
private fun LaidOutText(
    shown: ShownText,
    embeds: Map<String, InlineTextContent>,
    style: TextStyle,
    maxLines: Int,
    overflow: TextOverflow,
    codeBackground: Color,
    selectable: Boolean,
    anchors: LinkAnchors,
    modifier: Modifier,
) {
    val text = shown.text
    val codeRanges = remember(text) { text.getStringAnnotations(CODE_TAG, 0, text.length).map { TextRange(it.start, it.end) } }
    val textLineHeight = with(LocalDensity.current) { if (style.lineHeight.isSpecified) style.lineHeight.toPx() else Float.MAX_VALUE }
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val selection = LocalTextSelection.current.takeIf { selectable }
    val colors = LocalTextSelectionColors.current
    val selectableText = selection?.let {
        remember(shown, embeds, colors) {
            SelectableText(shown, embedPlaceholders(text, embeds).map { TextRange(it.start, it.end) }, colors)
        }
    }
    if (selection != null && selectableText != null) {
        DisposableEffect(selection, selectableText) { onDispose { selection.forget(selectableText) } }
    }
    val haptics = rememberHaptics()
    Text(
        text = text,
        style = style,
        maxLines = maxLines,
        overflow = overflow,
        inlineContent = embeds,
        onTextLayout = {
            if (codeRanges.isNotEmpty()) layout = it
            selectableText?.layout = it
            anchors.layout = it
        },
        modifier = modifier
            .onGloballyPositioned { anchors.coordinates = it }
            .drawBehind { layout?.let { drawCodeBackgrounds(it, codeRanges, codeBackground, textLineHeight) } }
            .then(if (selection != null && selectableText != null) Modifier.selectableText(selectableText, selection, haptics) else Modifier),
    )
}

/** 嵌了东西的每一行单独成段：先按实际宽度排一次版，找出它们所在的行，把这些行各自分成一段，分段处的换行符去掉；排出来的文字和原文的对应一起返回，复制时换回原文 */
private fun separateEmbedLines(rich: Rich, measurer: TextMeasurer, style: TextStyle, width: Int, maxLines: Int): ShownText {
    val source = rich.text
    val placeholders = embedPlaceholders(source, rich.embeds)
    val layout = measurer.measure(source, style, maxLines = maxLines, placeholders = placeholders, constraints = Constraints(maxWidth = width))
    val lines = placeholders.map { layout.getLineForOffset(it.start) }.distinct().sorted()
    val pieces = mutableListOf<ShownText.Piece>()
    val text = buildAnnotatedString {
        fun appendSource(from: Int, to: Int) {
            if (to <= from) return
            pieces += ShownText.Piece(length, from, to - from)
            append(source.subSequence(from, to))
        }
        var cursor = 0
        lines.forEach { line ->
            val start = layout.getLineStart(line)
            val lineEnd = layout.getLineEnd(line)
            val end = if (lineEnd > start && source[lineEnd - 1] == '\n') lineEnd - 1 else lineEnd
            val gapEnd = if (start > cursor && source[start - 1] == '\n') start - 1 else start
            appendSource(cursor, gapEnd)
            withStyle(ParagraphStyle()) { appendSource(start, end) }
            cursor = lineEnd
        }
        appendSource(cursor, source.length)
    }
    return ShownText(text, source, pieces)
}

/** 表情的显示大小：known 是已经知道的原图大小，onLoaded 在原图加载后报告它的大小 */
private class StickerSizing(val known: Map<String, IntSize?>, val density: Density, val onLoaded: (url: String, size: IntSize) -> Unit) {
    /** 还不知道原图大小时先占一个最大的方块 */
    fun placeholder(url: String): Placeholder {
        val natural = known[url]
        val (width, height) = if (natural == null) {
            STICKER_MAX to STICKER_MAX
        } else {
            val scale = minOf(1f, STICKER_MAX.value / maxOf(natural.width, natural.height))
            (natural.width * scale).dp to (natural.height * scale).dp
        }
        return with(density) { Placeholder(width.toSp(), height.toSp(), PlaceholderVerticalAlign.TextCenter) }
    }
}

/** 文字里一段链接在屏幕上的位置，给用户卡片当锚点：记着排好的文字和它在屏幕上的位置，点链接时按链接的标记找到那段字，换行了按每一行的范围算 */
private class LinkAnchors {
    var layout: TextLayoutResult? = null
    var coordinates: LayoutCoordinates? = null

    fun of(tag: String): CardAnchor? {
        val layout = layout ?: return null
        val coordinates = coordinates?.takeIf { it.isAttached } ?: return null
        val text = layout.layoutInput.text
        val range = text.getLinkAnnotations(0, text.length).firstOrNull { (it.item as? LinkAnnotation.Clickable)?.tag == tag } ?: return null
        val outline = layout.getPathForRange(range.start, range.end).apply { translate(coordinates.positionOnScreen()) }
        return CardAnchor(outline.getBounds(), outline)
    }
}

private fun build(
    inlines: List<Inline>,
    targets: List<Int>,
    scheme: ColorScheme,
    linkColor: Color,
    context: ContentContext,
    sizing: StickerSizing,
    replyTags: ReplyTagSizing?,
    anchors: LinkAnchors,
): Rich {
    val embeds = mutableMapOf<String, InlineTextContent>()
    val linkStyle = TextLinkStyles(SpanStyle(color = linkColor))
    val markStyle = TextLinkStyles(SpanStyle(color = scheme.primary, fontSize = MARK_SIZE, fontWeight = FontWeight.Medium))
    val text = buildAnnotatedString {
        targets.forEach { floor ->
            shownOnly {
                withLink(LinkAnnotation.Clickable("target-$floor", markStyle) { context.openFloor(floor) }) { append("→ #$floor") }
                append("  ")
            }
        }
        inlines.forEachIndexed { index, inline ->
            when (inline) {
                is Inline.Text -> if (inline.code) {
                    val start = length
                    shownOnly { append(INLINE_CODE_PAD) }
                    withStyle(inline.spanStyle()) { append(inline.text) }
                    shownOnly { append(INLINE_CODE_PAD) }
                    addStringAnnotation(CODE_TAG, "", start, length)
                } else {
                    withStyle(inline.spanStyle()) { append(inline.text) }
                }
                is Inline.Link -> withLink(LinkAnnotation.Clickable("link-$index", linkStyle) { context.openLink(inline.url, anchors.of("link-$index")) }) {
                    append(inline.text)
                }
                is Inline.Mention -> {
                    val openUser = context.openUser
                    if (openUser == null) {
                        withStyle(SpanStyle(color = linkColor)) { append("@${inline.name}") }
                    } else {
                        withLink(LinkAnnotation.Clickable("mention-$index", linkStyle) { openUser(null, inline.name, anchors.of("mention-$index")) }) {
                            append("@${inline.name}")
                        }
                    }
                }
                is Inline.FloorLink -> withLink(LinkAnnotation.Clickable("floor-$index", linkStyle) { context.openFloor(inline.floor) }) {
                    append("#${inline.floor}")
                }
                is Inline.ReplyMark -> shownOnly {
                    withStyle(SpanStyle(color = scheme.onSurfaceVariant, fontSize = MARK_SIZE)) { append("↩ #${inline.floor} ") }
                }
                is Inline.Reply -> {
                    val id = "reply-$index"
                    val target = inline.target
                    embeds[id] = InlineTextContent(checkNotNull(replyTags).placeholder(target.floor)) {
                        ReplyTag(listOf(ReplyTo(context.uids[target.name], target.floor)))
                    }
                    appendInlineContent(id, "@${target.name} #${target.floor}")
                }
                is Inline.Sticker -> {
                    val id = "sticker-$index"
                    embeds[id] = stickerContent(inline, sizing)
                    appendInlineContent(id, inline.text)
                }
                Inline.LineBreak -> append('\n')
            }
        }
    }
    return Rich(text, embeds)
}

/** block 拼进来的部分只为显示，复制时去掉 */
private fun AnnotatedString.Builder.shownOnly(block: AnnotatedString.Builder.() -> Unit) {
    val start = length
    block()
    addStringAnnotation(SHOWN_ONLY, "", start, length)
}

private fun Inline.Text.spanStyle() = SpanStyle(
    fontWeight = if (bold) FontWeight.Bold else null,
    fontStyle = if (italic) FontStyle.Italic else null,
    textDecoration = if (strike) TextDecoration.LineThrough else null,
    fontFamily = if (code) FontFamily.Monospace else null,
    fontSize = if (code) INLINE_CODE_SIZE else TextUnit.Unspecified,
)

/** 给行内代码逐行画圆角背景，代码跨行时每行各画一段，背景一行文字高、以行的中线为中心 */
private fun DrawScope.drawCodeBackgrounds(layout: TextLayoutResult, ranges: List<TextRange>, color: Color, textLineHeight: Float) {
    val radius = CornerRadius(INLINE_CODE_RADIUS.toPx())
    val inset = INLINE_CODE_LINE_INSET.toPx()
    ranges.forEach { range ->
        val firstLine = layout.getLineForOffset(range.start)
        val lastLine = layout.getLineForOffset(range.end - 1)
        for (line in firstLine..lastLine) {
            val left = if (line == firstLine) layout.getHorizontalPosition(range.start, usePrimaryDirection = true) else layout.getLineLeft(line)
            val right = if (line == lastLine) layout.getHorizontalPosition(range.end, usePrimaryDirection = true) else layout.getLineRight(line)
            val lineTop = layout.getLineTop(line)
            val lineBottom = layout.getLineBottom(line)
            val half = minOf(lineBottom - lineTop, textLineHeight) / 2
            val center = (lineTop + lineBottom) / 2
            val top = center - half + inset
            val bottom = center + half - inset
            drawRoundRect(color, Offset(left, top), Size(right - left, bottom - top), radius)
        }
    }
}

/** 按原图大小加载，才能知道它本来多大。视频表情放不了时换成它的静态图 */
private fun stickerContent(sticker: Inline.Sticker, sizing: StickerSizing) = InlineTextContent(sizing.placeholder(sticker.url)) {
    var failed by remember(sticker.url) { mutableStateOf(false) }
    val source = sticker.still?.takeIf { failed } ?: sticker.url
    AsyncImage(
        model = ImageRequest.Builder(LocalPlatformContext.current).data(source).size(ImageSize.ORIGINAL).build(),
        contentDescription = null,
        contentScale = ContentScale.Fit,
        onSuccess = { state -> sizing.onLoaded(sticker.url, IntSize(state.result.image.width, state.result.image.height)) },
        onError = { if (sticker.still != null) failed = true },
        modifier = Modifier.fillMaxSize(),
    )
}
