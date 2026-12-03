package com.coderzoe.seekx.core

import org.commonmark.Extension
import org.commonmark.ext.gfm.strikethrough.StrikethroughExtension
import org.commonmark.ext.gfm.tables.TablesExtension
import org.commonmark.parser.Parser
import org.commonmark.renderer.html.HtmlRenderer
import org.jsoup.Jsoup

/** 把 Markdown 转成内容块，和网页的 markdown-it 设置一致：单个换行算换行，不解析原始 HTML，表情短代码显示成表情；帖子和回复另外认 [PostSyntax] 的写法、照网页把网址和 @名字 变成链接（[Linkify]）、nsapp: 链接照网页写进 data-href（[NsappLinks]） */
internal object Markdown {
    private val SHORT_CODE = Regex(":([a-z]+\\d*):")
    private val plain = Converter(listOf(TablesExtension.create(), StrikethroughExtension.create()))
    private val post = Converter(listOf(TablesExtension.create(), StrikethroughExtension.create(), PostSyntax, Linkify, NsappLinks))

    /** 私信、系统通知、用户主页的说明 */
    fun blocks(text: String): List<Block> = plain.blocks(text, postId = null).map(::withStickers)

    /** 帖子和回复，postId 是内容所在的帖子，指向它某一层的链接认成楼层链接，不在帖子里时为 null */
    fun postBlocks(text: String, postId: Long?): List<Block> = post.blocks(text, postId).map(::withStickers)

    /** 不带插件转成的网页，和网页脚本里 markdown-it 转出来的一样，用来照网页做检查 */
    fun html(text: String): String = plain.html(text)

    /** 一套 Markdown 规则：转成 HTML，再照解析站点正文的办法解析 */
    private class Converter(extensions: List<Extension>) {
        private val parser = Parser.builder().extensions(extensions).build()
        private val renderer = HtmlRenderer.builder()
            .extensions(extensions)
            .softbreak("<br />")
            .escapeHtml(true)
            .sanitizeUrls(true)
            .build()

        fun html(text: String): String = renderer.render(parser.parse(text))

        fun blocks(text: String, postId: Long?): List<Block> = ContentParser(postId).parseBlocks(Jsoup.parse(html(text), NodeSeek.BASE_URL).body())
    }

    private fun withStickers(block: Block): Block = when (block) {
        is Block.Paragraph -> block.copy(inlines = block.inlines.flatMap(::withStickers))
        is Block.Heading -> block.copy(inlines = block.inlines.flatMap(::withStickers))
        is Block.Bullets -> block.copy(items = block.items.map { item -> item.map(::withStickers) })
        is Block.Quote -> block.copy(blocks = block.blocks.map(::withStickers))
        is Block.FloorQuote -> block.copy(blocks = block.blocks.map(::withStickers))
        is Block.Table -> block.copy(rows = block.rows.map { row -> row.map { it.copy(blocks = it.blocks.map(::withStickers)) } })
        is Block.Tabs -> block.copy(tabs = block.tabs.map { it.copy(blocks = it.blocks.map(::withStickers)) })
        is Block.Alert -> block.copy(blocks = block.blocks.map(::withStickers))
        is Block.Details -> block.copy(blocks = block.blocks.map(::withStickers))
        is Block.Code, is Block.Image, is Block.Vote, is Block.Receive, Block.Divider -> block
    }

    /** 文字里的 :ac01: 这样的短代码换成表情，行内代码里的不换 */
    private fun withStickers(inline: Inline): List<Inline> {
        if (inline !is Inline.Text || inline.code) return listOf(inline)
        val result = mutableListOf<Inline>()
        var rest = 0
        for (match in SHORT_CODE.findAll(inline.text)) {
            val sticker = Stickers.inline(match.groupValues[1]) ?: continue
            if (match.range.first > rest) result += inline.copy(text = inline.text.substring(rest, match.range.first))
            result += sticker
            rest = match.range.last + 1
        }
        if (rest < inline.text.length) result += inline.copy(text = inline.text.substring(rest))
        return result
    }

    /** 没开 Markdown 的消息原样显示，只保留换行 */
    fun plainBlocks(text: String): List<Block> {
        val inlines = text.lines().flatMapIndexed { index, line ->
            val content = listOf(Inline.Text(line)).filter { line.isNotEmpty() }
            if (index == 0) content else listOf(Inline.LineBreak) + content
        }
        return listOf(Block.Paragraph(inlines))
    }
}
