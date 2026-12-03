package com.coderzoe.seekx.core

private const val BLOCK_GAP = " "

/** 取出通知里显示的楼层内容 */
internal object Snippets {
    fun of(comment: Comment, title: String) = FloorSnippet(title, ownWords(comment.body), targets(comment.body))

    /** 这层自己写的话，不含引用的内容；链接和提及都变成普通文字，只留文字和表情 */
    private fun ownWords(body: CommentBody): List<Inline> {
        val blocks = body.sections.ownBlocks()
        val result = mutableListOf<Inline>()
        var length = 0
        for ((index, inline) in blocks.flatMapIndexed { index, block -> inlinesOf(block, index > 0) }.withIndex()) {
            if (index > 0 && length >= SNIPPET_MAX_LENGTH) break
            when (inline) {
                is Inline.Text -> {
                    result += inline.copy(text = inline.text.take(SNIPPET_MAX_LENGTH - length))
                    length += inline.text.length
                }
                else -> result += inline
            }
        }
        return result
    }

    private fun inlinesOf(block: Block, gap: Boolean): List<Inline> {
        val inlines = block.inlineText().mapNotNull(::plain)
        return if (gap && inlines.isNotEmpty()) listOf(Inline.Text(BLOCK_GAP)) + inlines else inlines
    }

    private fun plain(inline: Inline): Inline? = when (inline) {
        is Inline.Text -> inline.copy(code = false)
        is Inline.Link -> Inline.Text(inline.text)
        is Inline.Mention -> Inline.Text("@${inline.name}")
        is Inline.FloorLink -> Inline.Text("#${inline.floor}")
        is Inline.Sticker -> inline
        is Inline.ReplyMark -> null
        is Inline.Reply -> Inline.Text("@${inline.target.name} #${inline.target.floor}")
        Inline.LineBreak -> Inline.Text(BLOCK_GAP)
    }

    private fun targets(body: CommentBody): List<SnippetTarget> {
        val quotes = body.sections.flatMap { it.blocks }.filterIsInstance<Block.FloorQuote>()
            .map { SnippetTarget(it.floor, it.name, ReplyKind.Quote) }
        val replies = body.sections.flatMap { it.targets }.map { SnippetTarget(it.floor, it.name, ReplyKind.Reply) }
        return (quotes + replies).distinctBy { it.floor }
    }
}
