package com.coderzoe.seekx.core

import java.time.ZoneId

/** 草稿里"回复""引用"按钮写进去的一段，编辑框把它显示成标签和卡片；start 到 end 是它在草稿里的位置，不含后面的空格和换行 */
sealed interface DraftMark {
    val start: Int
    val end: Int

    /** 回复标记：@名字 [#楼层](链接) */
    data class Reply(override val start: Int, override val end: Int, val name: String, val floor: Int) : DraftMark

    /** 引用块：第一行是回复标记加发布时间，下面每行是 "> 原文"；removeEnd 是去掉这块时删到哪里，连同引用按钮写在后面的空行 */
    data class Quote(override val start: Int, override val end: Int, val quote: Block.FloorQuote, val removeEnd: Int) : DraftMark
}

/** 回复草稿的规则：站点只有一个编辑框，"回复"和"引用"按钮都是往草稿里追加内容 */
internal object Draft {
    private const val QUOTE_MARK = ">"

    /** 引用按钮写完引用块后跟的换行数，[separated] 让下一段和它隔一个空行 */
    private const val QUOTE_TRAILING_NEWLINES = 2

    /** 草稿里指向帖子 postId 的回复标记和引用块，按位置先后；引用块第一行里的回复标记属于引用块 */
    fun marks(text: String, postId: Long): List<DraftMark> {
        val replyMark = replyMarkPattern(postId)
        val quotes = quoteBlocks(text, postId, Regex("> $replyMark ?$QUOTE_TIME_PREFIX.*"))
        val replies = Regex(replyMark).findAll(text)
            .filter { match -> quotes.none { match.range.first in it.start until it.end } }
            .mapNotNull { match -> match.groupValues[2].toIntOrNull()?.let { DraftMark.Reply(match.range.first, match.range.last + 1, match.groupValues[1], it) } }
        return (quotes + replies).sortedBy { it.start }
    }

    /** 引用块：第一行是引用按钮写的样子（head），连同后面以 ">" 开头的行；整块照帖子 postId 正文的规则解析，是楼层引用才算 */
    private fun quoteBlocks(text: String, postId: Long, head: Regex): List<DraftMark.Quote> {
        val lines = lineRanges(text)
        val blocks = mutableListOf<DraftMark.Quote>()
        var index = 0
        while (index < lines.size) {
            if (!head.matches(text.substring(lines[index]))) {
                index++
                continue
            }
            var next = index + 1
            while (next < lines.size && text.substring(lines[next]).startsWith(QUOTE_MARK)) next++
            val end = lines[next - 1].last + 1
            val quote = Markdown.postBlocks(text.substring(lines[index].first, end), postId).singleOrNull() as? Block.FloorQuote
            if (quote != null) {
                var removeEnd = end
                repeat(QUOTE_TRAILING_NEWLINES) { if (removeEnd < text.length && text[removeEnd] == '\n') removeEnd++ }
                blocks += DraftMark.Quote(lines[index].first, end, quote, removeEnd)
            }
            index = next
        }
        return blocks
    }

    /** "回复"按钮写入的、指向帖子 postId 某一层的标记：@名字 [#楼层](链接)，名字和楼层是第一、二组 */
    private fun replyMarkPattern(postId: Long) =
        "@([^\\s\\[\\]()]+) \\[#(\\d+)]\\(${Regex.escape(NodeSeek.BASE_URL)}/post-$postId-\\d+#\\d+\\)"

    /** 每一行在文字里的位置，不含换行 */
    private fun lineRanges(text: String): List<IntRange> {
        val ranges = mutableListOf<IntRange>()
        var start = 0
        while (start <= text.length) {
            val newline = text.indexOf('\n', start).takeIf { it >= 0 } ?: text.length
            ranges += start until newline
            start = newline + 1
        }
        return ranges
    }

    /** 追加回复标记，已经以这个标记结尾时不重复 */
    fun withReply(draft: String, postId: Long, floor: Int, name: String): String {
        val mark = replyMark(postId, floor, name)
        return if (draft.endsWith(mark)) draft else draft + mark
    }

    /** 追加引用：头部是回复标记和发布时间，下面是原文的每一行；这一层要有作者名字 */
    fun withQuote(draft: String, postId: Long, comment: Comment, zone: ZoneId): String {
        val name = requireNotNull(comment.author.user.name) { "引用的楼层要有作者名字" }
        val edited = comment.editedAt?.let { "$QUOTE_EDIT_PREFIX${SiteTime.text(it, zone)}" }.orEmpty()
        val head = "> ${replyMark(postId, comment.floor, name)}$QUOTE_TIME_PREFIX${comment.createdAt?.let { SiteTime.text(it, zone) }.orEmpty()}$edited"
        val body = comment.markdown.lines().joinToString("\n") { "> $it" }
        return "${separated(draft)}$head\n$body\n\n"
    }

    /** 站点"回复"按钮写入的标记 */
    fun replyMark(postId: Long, floor: Int, name: String): String {
        val url = NodeSeek.BASE_URL + Posts.floorPath(postId, floor)
        return "@$name [#$floor]($url) "
    }

    /** 草稿已有内容时，新内容和它隔一个空行 */
    private fun separated(draft: String) = when {
        draft.isEmpty() || draft.endsWith("\n\n") -> draft
        draft.endsWith("\n") -> "$draft\n"
        else -> "$draft\n\n"
    }
}
