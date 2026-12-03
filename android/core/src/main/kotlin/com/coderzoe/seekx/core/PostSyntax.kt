package com.coderzoe.seekx.core

import org.commonmark.node.AbstractVisitor
import org.commonmark.node.BlockQuote
import org.commonmark.node.CustomBlock
import org.commonmark.node.HardLineBreak
import org.commonmark.node.Node
import org.commonmark.node.Paragraph
import org.commonmark.node.SoftLineBreak
import org.commonmark.node.Text
import org.commonmark.parser.Parser
import org.commonmark.parser.PostProcessor
import org.commonmark.parser.block.AbstractBlockParser
import org.commonmark.parser.block.AbstractBlockParserFactory
import org.commonmark.parser.block.BlockContinue
import org.commonmark.parser.block.BlockStart
import org.commonmark.parser.block.MatchedBlockParser
import org.commonmark.parser.block.ParserState
import org.commonmark.renderer.NodeRenderer
import org.commonmark.renderer.html.HtmlNodeRendererContext
import org.commonmark.renderer.html.HtmlRenderer
import org.commonmark.node.Block as MarkdownBlock

/** 站点帖子和回复的 Markdown 比私信多的三种写法：提示块（引用的第一行是 `[!类型]`）、折叠块（`::: details 标题`）、标签页（`:::: tabs` 里一个个 `::: tab-item 标签名`），转成和站点一样的 HTML 再交给 [ContentParser] */
internal object PostSyntax : Parser.ParserExtension, HtmlRenderer.HtmlRendererExtension {
    override fun extend(parserBuilder: Parser.Builder) {
        parserBuilder.customBlockParserFactory(ContainerStart)
        parserBuilder.postProcessor(AlertQuotes)
    }

    override fun extend(rendererBuilder: HtmlRenderer.Builder) {
        rendererBuilder.nodeRendererFactory(::PostNodeRenderer)
    }
}

/** 缩进这么多以上算代码块，不认容器的开头和收尾 */
private const val CODE_INDENT = 4

private class FoldNode(val title: String) : CustomBlock()

private class TabsNode : CustomBlock()

private class TabNode(val title: String) : CustomBlock()

private class AlertNode(val kind: AlertKind, val fold: AlertFold, val title: String) : CustomBlock()

/** 容器的开头：三个以上冒号，后面是 `details 标题`、`tabs` 或 `tab-item 标签名`，别的不认，照原样当文字 */
private object ContainerStart : AbstractBlockParserFactory() {
    private val OPENING = Regex("^(:{3,})(.*)$")
    private val DETAILS = Regex("^details\\s+(.+)$")
    private val TAB = Regex("^tab-item\\s+(.+)$")

    override fun tryStart(state: ParserState, matchedBlockParser: MatchedBlockParser): BlockStart? {
        if (state.indent >= CODE_INDENT) return BlockStart.none()
        val line = state.line.content
        val match = OPENING.matchEntire(line.subSequence(state.nextNonSpaceIndex, line.length)) ?: return BlockStart.none()
        val info = match.groupValues[2].trim()
        val node = DETAILS.matchEntire(info)?.let { FoldNode(it.groupValues[1]) }
            ?: TAB.matchEntire(info)?.let { TabNode(it.groupValues[1]) }
            ?: TabsNode().takeIf { info == "tabs" }
            ?: return BlockStart.none()
        return BlockStart.of(ContainerParser(node, match.groupValues[1].length)).atIndex(line.length)
    }
}

/** 容器里面是普通的 Markdown，遇到一行冒号不少于开头的收尾就结束 */
private class ContainerParser(private val node: CustomBlock, private val fence: Int) : AbstractBlockParser() {
    override fun getBlock(): MarkdownBlock = node

    override fun isContainer(): Boolean = true

    override fun canContain(childBlock: MarkdownBlock): Boolean = true

    override fun tryContinue(state: ParserState): BlockContinue? {
        val line = state.line.content
        val rest = line.subSequence(state.nextNonSpaceIndex, line.length)
        val colons = rest.takeWhile { it == ':' }.length
        return if (state.indent < CODE_INDENT && colons >= fence && rest.drop(colons).isBlank()) BlockContinue.finished() else BlockContinue.atIndex(state.index)
    }
}

/** 第一行是 `[!类型]`、下面还有内容的引用换成提示块，类型照站点转成小写再认 */
private object AlertQuotes : PostProcessor {
    private val MARKER = Regex("^\\[!(note|tip|important|warning|caution)]([+-]?)(?:\\s+(.*))?$")

    override fun process(document: Node): Node {
        document.accept(object : AbstractVisitor() {
            override fun visit(blockQuote: BlockQuote) {
                visitChildren(blockQuote)
                toAlert(blockQuote)
            }
        })
        return document
    }

    private fun toAlert(quote: BlockQuote) {
        val paragraph = quote.firstChild as? Paragraph ?: return
        val marker = paragraph.firstChild as? Text ?: return
        val lineBreak = marker.next
        if (lineBreak !is SoftLineBreak && lineBreak !is HardLineBreak) return
        val match = MARKER.matchEntire(marker.literal.trim().lowercase()) ?: return
        val kind = AlertKind.entries.first { it.key == match.groupValues[1] }
        val fold = when (match.groupValues[2]) {
            "+" -> AlertFold.Open
            "-" -> AlertFold.Closed
            else -> AlertFold.Fixed
        }
        marker.unlink()
        lineBreak.unlink()
        if (paragraph.firstChild == null) paragraph.unlink()
        val alert = AlertNode(kind, fold, match.groupValues[3].trim().ifEmpty { kind.title })
        generateSequence(quote.firstChild) { it.next }.toList().forEach(alert::appendChild)
        quote.insertAfter(alert)
        quote.unlink()
    }
}

/** 三种写法的 HTML 照站点的插件生成，[ContentParser] 认的就是这个样子 */
private class PostNodeRenderer(private val context: HtmlNodeRendererContext) : NodeRenderer {
    private val html = context.writer

    override fun getNodeTypes(): Set<Class<out Node>> = setOf(FoldNode::class.java, TabsNode::class.java, TabNode::class.java, AlertNode::class.java)

    override fun render(node: Node) {
        when (node) {
            is FoldNode -> wrap(node, "details") { titled("summary", emptyMap(), node.title) }
            is TabsNode -> wrap(node, "div", mapOf("class" to "nsk-magic-tabs"))
            is TabNode -> {
                titled("div", mapOf("class" to "nsk-magic-tab-title"), node.title)
                wrap(node, "div", mapOf("class" to "nsk-magic-tab-body"))
            }
            is AlertNode -> {
                val foldable = node.fold != AlertFold.Fixed
                val attrs = buildMap {
                    put("class", "markdown-alert markdown-alert-${node.kind.key}")
                    if (node.fold == AlertFold.Open) put("open", "")
                }
                wrap(node, if (foldable) "details" else "div", attrs) {
                    titled(if (foldable) "summary" else "span", mapOf("class" to "markdown-alert-title"), node.title)
                }
            }
        }
    }

    private fun titled(tag: String, attrs: Map<String, String>, title: String) {
        html.tag(tag, attrs)
        html.text(title)
        html.tag("/$tag")
    }

    private fun wrap(node: Node, tag: String, attrs: Map<String, String> = emptyMap(), head: () -> Unit = {}) {
        html.line()
        html.tag(tag, attrs)
        head()
        var child = node.firstChild
        while (child != null) {
            val next = child.next
            context.render(child)
            child = next
        }
        html.tag("/$tag")
        html.line()
    }
}
