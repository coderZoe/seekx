package com.coderzoe.seekx.core

import org.commonmark.node.AbstractVisitor
import org.commonmark.node.Image
import org.commonmark.node.Link
import org.commonmark.node.Node
import org.commonmark.node.Text
import org.commonmark.parser.Parser
import org.commonmark.parser.PostProcessor
import org.commonmark.renderer.html.AttributeProvider
import org.commonmark.renderer.html.HtmlRenderer

/** 网页发帖编辑器的 markdown-it 开着 linkify：照它把正文字里的网址、@名字换成链接（[LinkifyRules]），链接的地址和显示的字照 markdown-it 的 normalizeLink、normalizeLinkText */
internal object Linkify : Parser.ParserExtension, PostProcessor {
    override fun extend(parserBuilder: Parser.Builder) {
        parserBuilder.postProcessor(this)
    }

    override fun process(document: Node): Node {
        document.accept(object : AbstractVisitor() {
            override fun visit(link: Link) = Unit

            override fun visit(image: Image) = Unit

            override fun visit(text: Text) = linkify(text)
        })
        return document
    }

    /** 把一段字里认出的链接换成链接节点，前后的字留成原样 */
    private fun linkify(node: Text) {
        val text = node.literal
        val found = LinkifyRules.match(text)
        if (found.isEmpty()) return
        var done = 0
        found.forEach { link ->
            if (link.start > done) node.insertBefore(Text(text.substring(done, link.start)))
            node.insertBefore(Link(linkHref(link.url), null).apply { appendChild(Text(shownText(link))) })
            done = link.end
        }
        if (done < text.length) node.insertBefore(Text(text.substring(done)))
        node.unlink()
    }

    /** 不带协议的网址照网页先补上 http:// 再去掉 */
    private fun shownText(link: LinkifyRules.Found): String =
        if (link.schema.isEmpty()) linkText(HTTP + link.text).removePrefix(HTTP) else linkText(link.text)

    private const val HTTP = "http://"
}

/** 网页渲染链接时把 nsapp: 链接的地址挪进 data-href、href 换成空的脚本地址，正文解析靠 data-href 认出投票和收款码 */
internal object NsappLinks : HtmlRenderer.HtmlRendererExtension {
    private const val SCHEME = "nsapp:"
    private const val DEAD_HREF = "javascript://void(0)"

    override fun extend(rendererBuilder: HtmlRenderer.Builder) {
        rendererBuilder.attributeProviderFactory {
            AttributeProvider { node, _, attributes ->
                if (node is Link && node.destination.lowercase().startsWith(SCHEME)) {
                    attributes["href"] = DEAD_HREF
                    attributes["data-href"] = node.destination
                }
            }
        }
    }
}
