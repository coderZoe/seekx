package com.coderzoe.seekx.core

import org.jsoup.nodes.Element
import org.jsoup.nodes.Node
import org.jsoup.nodes.TextNode

/** 把站点渲染好的正文 HTML 解析成内容块；postId 是正文所在的帖子，指向这个帖子某一层的链接变成楼层引用，不在帖子里的内容为 null */
internal class ContentParser(private val postId: Long?) {

    fun parse(article: Element): CommentBody = CommentBody(toSections(parseBlocks(article)))

    /** parent 里的内容；里面套得太深的地方先换成文字（会改 parent） */
    fun parseBlocks(parent: Element): List<Block> {
        limitNesting(parent)
        return blocksIn(parent)
    }

    /** 套到第 [MAX_NESTING] 层还有里层元素的，那一层只留文字 */
    private fun limitNesting(root: Element) {
        var level = listOf(root)
        repeat(MAX_NESTING) { level = level.flatMap { it.children() } }
        level.filter { it.childrenSize() > 0 }.forEach { it.text(it.text()) }
    }

    private fun blocksIn(parent: Element): List<Block> = parseNodes(parent.childNodes())

    private fun parseNodes(nodes: List<Node>): List<Block> {
        val flow = Flow()
        nodes.forEach { node -> walkBlock(node, flow) }
        return flow.finish()
    }

    private fun walkBlock(node: Node, flow: Flow) {
        when {
            node !is Element -> walkInline(node, InlineStyle(), flow)
            node.tagName() == "p" -> {
                flow.flush()
                node.childNodes().forEach { walkInline(it, InlineStyle(), flow) }
                flow.flush()
            }
            node.tagName() in HEADINGS -> flow.add(Block.Heading(node.tagName().drop(1).toInt(), inlinesOf(node)))
            node.tagName() == "ul" || node.tagName() == "ol" -> flow.add(parseList(node))
            node.tagName() == "blockquote" -> flow.add(quoteBlock(blocksIn(node)))
            node.tagName() == "pre" -> flow.add(parseCode(node))
            node.tagName() == "table" -> flow.add(parseTable(node))
            node.tagName() == "hr" -> flow.add(Block.Divider)
            node.hasClass("nsk-magic-tabs") -> flow.add(parseTabs(node))
            node.hasClass("markdown-alert") -> flow.add(parseAlert(node))
            node.tagName() == "details" -> flow.add(parseDetails(node))
            node.tagName() in CONTAINERS -> node.childNodes().forEach { walkBlock(it, flow) }
            else -> walkInline(node, InlineStyle(), flow)
        }
    }

    private fun walkInline(node: Node, style: InlineStyle, flow: Flow) {
        when (node) {
            is TextNode -> flow.text(style.apply(node.text()))
            is Element -> when (node.tagName()) {
                "br" -> flow.add(Inline.LineBreak)
                "strong", "b" -> walkChildren(node, style.copy(bold = true), flow)
                "em", "i" -> walkChildren(node, style.copy(italic = true), flow)
                "del", "s" -> walkChildren(node, style.copy(strike = true), flow)
                "code" -> walkChildren(node, style.copy(code = true), flow)
                "a" -> walkLink(node, style, flow)
                "img" -> walkImage(node, flow)
                "video" -> if (node.hasClass("sticker")) walkVideoSticker(node, flow)
                "iframe" -> flow.add(Inline.Link(node.absUrl("src"), node.absUrl("src")))
                else -> walkChildren(node, style, flow)
            }
        }
    }

    private fun walkChildren(element: Element, style: InlineStyle, flow: Flow) {
        element.childNodes().forEach { walkInline(it, style, flow) }
    }

    private fun walkLink(link: Element, style: InlineStyle, flow: Flow) {
        val appLink = link.attr("data-href")
        Votes.linkId(appLink)?.let {
            flow.add(Block.Vote(it))
            return
        }
        ReceiveCodes.parse(appLink)?.let {
            flow.add(Block.Receive(it))
            return
        }
        val href = link.attr("href")
        val text = link.text()
        val floor = Posts.link(href)?.takeIf { it.postId == postId }?.floor
        when {
            link.childNodes().singleOrNull() is Element && link.selectFirst("img") != null -> walkChildren(link, style, flow)
            SiteLinks.path(href)?.startsWith(MENTION_PATH) == true -> flow.add(Inline.Mention(text.removePrefix("@")))
            floor != null && text == "#$floor" -> flow.add(Inline.FloorLink(floor))
            href.startsWith(JUMP_PATH) -> flow.add(Inline.Link(text, decode(href.removePrefix(JUMP_PATH))))
            else -> flow.add(Inline.Link(text, link.absUrl("href").ifEmpty { href }))
        }
    }

    /** 视频表情，认不出来的留一个文字占住位置 */
    private fun walkVideoSticker(video: Element, flow: Flow) {
        val sticker = Stickers.video(video.select("source").map { it.absUrl("src") })
        if (sticker != null) flow.add(sticker) else flow.text(Inline.Text(UNKNOWN_STICKER_TEXT))
    }

    private fun walkImage(image: Element, flow: Flow) {
        val url = image.absUrl("src")
        val alt = image.attr("alt")
        if (image.hasClass("sticker")) flow.add(Stickers.image(url)) else flow.add(Block.Image(url, alt))
    }

    private fun inlinesOf(element: Element): List<Inline> {
        val flow = Flow()
        walkChildren(element, InlineStyle(), flow)
        return flow.finish().filterIsInstance<Block.Paragraph>().flatMap { it.inlines }
    }

    private fun parseList(list: Element) = Block.Bullets(
        start = if (list.tagName() == "ol") list.attr("start").toIntOrNull() ?: 1 else null,
        items = list.children().filter { it.tagName() == "li" }.map(::blocksIn),
    )

    private fun parseCode(pre: Element): Block.Code {
        val code = (pre.selectFirst("code") ?: pre).clone()
        val language = code.classNames().firstOrNull { it.startsWith("language-") }?.removePrefix("language-")
        code.select("span[data-ansicode]").forEach { span ->
            span.replaceWith(TextNode(span.attr("data-ansicode").toIntOrNull()?.toChar()?.toString().orEmpty()))
        }
        val runs = if (language == TERMINAL_LANGUAGE) AnsiParser.parse(code.wholeText().trimEnd('\n')) else CodeHighlight.parse(code)
        return Block.Code(language, runs)
    }

    private fun parseTable(table: Element) = Block.Table(
        table.select("tr").map { row ->
            row.children().filter { it.tagName() == "th" || it.tagName() == "td" }
                .map { cell -> TableCell(blocksIn(cell), cell.tagName() == "th") }
        },
    )

    private fun parseTabs(tabs: Element): Block.Tabs {
        val children = tabs.children()
        return Block.Tabs(
            children.filter { it.hasClass("nsk-magic-tab-title") }.map { title ->
                val body = title.nextElementSibling()?.takeIf { it.hasClass("nsk-magic-tab-body") }
                ContentTab(title.text(), body?.let(::blocksIn).orEmpty())
            },
        )
    }

    /** 提示块：站点生成 `div.markdown-alert-类型`，能折叠的是 `details.markdown-alert-类型`（展开的带 open），第一个孩子是标题，后面是内容 */
    private fun parseAlert(alert: Element): Block.Alert {
        val title = alert.children().firstOrNull { it.hasClass("markdown-alert-title") }
        val fold = when {
            alert.tagName() != "details" -> AlertFold.Fixed
            alert.hasAttr("open") -> AlertFold.Open
            else -> AlertFold.Closed
        }
        return Block.Alert(
            kind = AlertKind.entries.firstOrNull { alert.hasClass("markdown-alert-${it.key}") } ?: AlertKind.Note,
            title = title?.text()?.trim().orEmpty(),
            fold = fold,
            blocks = parseNodes(alert.childNodes().filter { it !== title }),
        )
    }

    /** 折叠块：站点生成 `<details><summary>标题</summary>内容</details>` */
    private fun parseDetails(details: Element): Block.Details {
        val summary = details.children().firstOrNull { it.tagName() == "summary" }
        return Block.Details(summary?.text()?.trim().orEmpty(), details.hasAttr("open"), parseNodes(details.childNodes().filter { it !== summary }))
    }

    /** 跳转链接里编码过的真实地址；写错了解不开时照原文 */
    private fun decode(text: String) = decodeForm(text) ?: text

    private data class InlineStyle(
        val bold: Boolean = false,
        val italic: Boolean = false,
        val strike: Boolean = false,
        val code: Boolean = false,
    ) {
        fun apply(text: String) = Inline.Text(text, bold, italic, strike, code)
    }

    /** 收集连续的段落内容，遇到块级内容时结束当前段落 */
    private class Flow {
        private val blocks = mutableListOf<Block>()
        private val inlines = mutableListOf<Inline>()

        fun text(text: Inline.Text) {
            val atLineStart = inlines.isEmpty() || inlines.last() == Inline.LineBreak
            val content = if (atLineStart) text.copy(text = text.text.trimStart()) else text
            if (content.text.isNotEmpty()) inlines += content
        }

        fun add(inline: Inline) {
            inlines += inline
        }

        fun add(block: Block) {
            flush()
            blocks += block
        }

        fun flush() {
            val content = inlines.trimLeadingBlank().dropLastWhile { it.isBlank() }
            if (content.isNotEmpty()) blocks += Block.Paragraph(content)
            inlines.clear()
        }

        fun finish(): List<Block> {
            flush()
            return blocks
        }
    }

    private companion object {
        val HEADINGS = setOf("h1", "h2", "h3", "h4", "h5", "h6")
        val CONTAINERS = setOf("div", "section", "article", "center", "figure")
        const val JUMP_PATH = "/jump?to="
    }
}

internal fun Inline.isBlank() = this == Inline.LineBreak || (this is Inline.Text && text.isBlank())

internal fun List<Inline>.trimLeadingBlank(): List<Inline> {
    val content = dropWhile { it.isBlank() }.toMutableList()
    (content.firstOrNull() as? Inline.Text)?.let { content[0] = it.copy(text = it.text.trimStart()) }
    return content
}
