package com.coderzoe.seekx.core

/** "引用"按钮写的标记里，发布时间和编辑时间前面的字 */
internal const val QUOTE_TIME_PREFIX = "发布于"
internal const val QUOTE_EDIT_PREFIX = "，编辑于"

/** 站点"回复"按钮生成的标记：一个 @名字 加一个楼层链接。end 是标记之后的位置 */
private class Marker(val target: ReplyTarget, val end: Int)

/** 段落里的一段：开头的标记和后面的文字 */
private class Piece(val markers: List<Marker>, val inlines: List<Inline>)

private class QuoteHead(val target: ReplyTarget, val time: String, val rest: List<Inline>)

/** 由引用块的内容得到内容块：开头是"引用"按钮生成的标记时是楼层引用，否则是普通引用 */
internal fun quoteBlock(blocks: List<Block>): Block {
    val first = blocks.firstOrNull() as? Block.Paragraph ?: return Block.Quote(blocks)
    val head = quoteHead(first.inlines) ?: return Block.Quote(blocks)
    val rest = listOfNotNull(Block.Paragraph(head.rest).takeIf { head.rest.isNotEmpty() }) + blocks.drop(1)
    return Block.FloorQuote(head.target.floor, head.target.name, head.time, rest.map(::markQuotedReplies))
}

/** 按回复标记分段：标记之后的内容属于它指向的楼层，连续的标记共用后面的内容 */
internal fun toSections(blocks: List<Block>): List<ReplySection> {
    val sections = mutableListOf<ReplySection>()
    var targets = emptyList<ReplyTarget>()
    var content = mutableListOf<Block>()

    fun close() {
        if (targets.isNotEmpty() || content.isNotEmpty()) sections += ReplySection(targets, content)
        targets = emptyList()
        content = mutableListOf()
    }

    for (block in blocks) {
        if (block !is Block.Paragraph) {
            content += block
            continue
        }
        for (piece in splitAtMarkers(block.inlines)) {
            if (piece.markers.isNotEmpty()) {
                if (content.isNotEmpty()) close()
                targets = targets + piece.markers.map { it.target }
            }
            if (piece.inlines.isNotEmpty()) content += Block.Paragraph(piece.inlines)
        }
    }
    close()
    return sections
}

private fun quoteHead(inlines: List<Inline>): QuoteHead? {
    val marker = markerAt(inlines, 0) ?: return null
    val time = inlines.getOrNull(marker.end) as? Inline.Text ?: return null
    if (!time.text.trimStart().startsWith(QUOTE_TIME_PREFIX)) return null
    val rest = inlines.drop(marker.end + 1).trimLeadingBlank()
    return QuoteHead(marker.target, time.text.trim().removePrefix(QUOTE_TIME_PREFIX).trim(), rest)
}

/** 引用原文里的回复标记不是这条评论的回复关系，换成小标记，指向楼主的不显示 */
private fun markQuotedReplies(block: Block): Block {
    if (block !is Block.Paragraph) return block
    val result = mutableListOf<Inline>()
    var rest = block.inlines
    while (rest.isNotEmpty()) {
        val marker = markerAt(rest, 0)
        if (marker == null) {
            result += rest.first()
            rest = rest.drop(1)
        } else {
            if (marker.target.floor != OP_FLOOR) result += Inline.ReplyMark(marker.target.floor)
            rest = rest.drop(marker.end).trimLeadingBlank()
        }
    }
    return Block.Paragraph(result)
}

/** 预览里正文段落的回复标记换成 [Inline.Reply]，和编辑框里一样显示成回复标签，标记后面的文字照原样 */
internal fun markReplies(block: Block): Block {
    if (block !is Block.Paragraph) return block
    val result = mutableListOf<Inline>()
    var index = 0
    while (index < block.inlines.size) {
        val marker = markerAt(block.inlines, index)
        if (marker == null) {
            result += block.inlines[index++]
        } else {
            result += Inline.Reply(marker.target)
            index = marker.end
        }
    }
    return Block.Paragraph(result)
}

/** 在标记处切开段落。标记之间没有文字时算连续的标记，文字归最后一组标记 */
private fun splitAtMarkers(inlines: List<Inline>): List<Piece> {
    val pieces = mutableListOf<Piece>()
    var markers = mutableListOf<Marker>()
    var text = mutableListOf<Inline>()
    var index = 0
    while (index < inlines.size) {
        val marker = markerAt(inlines, index)
        if (marker == null) {
            text += inlines[index++]
            continue
        }
        if (text.any { !it.isBlank() }) {
            pieces += Piece(markers, text.trimLeadingBlank())
            markers = mutableListOf()
        }
        text = mutableListOf()
        markers += marker
        index = marker.end
    }
    pieces += Piece(markers, text.trimLeadingBlank())
    return pieces
}

private fun markerAt(inlines: List<Inline>, index: Int): Marker? {
    val mention = inlines.getOrNull(index) as? Inline.Mention ?: return null
    var next = index + 1
    if (inlines.getOrNull(next)?.isBlank() == true) next++
    val ref = inlines.getOrNull(next) as? Inline.FloorLink ?: return null
    return Marker(ReplyTarget(ref.floor, mention.name), next + 1)
}
