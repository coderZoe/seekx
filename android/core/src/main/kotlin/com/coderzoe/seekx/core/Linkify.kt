package com.coderzoe.seekx.core

import java.net.IDN
import java.net.URLDecoder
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

/** 这几种协议和没写协议的地址才换域名的写法，照 markdown-it */
private val RECODED_PROTOCOLS = setOf("http:", "https:", "mailto:")
private val PROTOCOL = Regex("^([a-z0-9.+-]+:)", RegexOption.IGNORE_CASE)
private val PERCENT_RUN = Regex("(%[a-fA-F0-9]{2})+")

/** 写成 ASCII 的国际化域名开头 */
private const val ACE_PREFIX = "xn--"

/** 显示时不解开的字 */
private const val KEEP_ESCAPED = ";/?:@&=+$,#%"

/** 地址里可以直接写的符号，字母和数字之外 */
private const val URL_SAFE = ";/?:@&=+$,-_.!~*'()#"

/** encodeURIComponent 不编码的符号，字母和数字之外 */
private const val COMPONENT_SAFE = "-_.!~*'()"

/** 链接显示的字：域名里的 xn-- 换回原来的字，%XX 解成字（[KEEP_ESCAPED] 不解） */
internal fun linkText(url: String): String = percentDecode(recodeHost(url) { if (it.contains(ACE_PREFIX, ignoreCase = true)) IDN.toUnicode(it) else it })

/** 链接的地址：域名换成 xn--，不能直接写在地址里的字编成 %XX，已经编过的不再编 */
internal fun linkHref(url: String): String = percentEncode(recodeHost(url) { host -> if (host.all { it.code < 0x80 }) host else IDN.toASCII(host) })

/** 解开表单编码（+ 是空格，%XX 按 UTF-8 解开），和 URLDecoder 一样；% 后面不是两位十六进制数时为 null，不抛出 */
internal fun decodeForm(text: String): String? = try {
    URLDecoder.decode(text, Charsets.UTF_8.name())
} catch (_: IllegalArgumentException) {
    null
}

/** 和 encodeURIComponent 一样编码 */
internal fun percentEncodeComponent(text: String): String = buildString {
    text.toByteArray(Charsets.UTF_8).forEach { byte ->
        val c = (byte.toInt() and 0xFF).toChar()
        if (c.isAsciiLetterOrDigit() || c in COMPONENT_SAFE) append(c) else append('%').append(hex(byte.toInt() and 0xFF))
    }
}

/** 换掉地址里的域名，照 mdurl.parse 找域名：在 // 之后、用户名的 @ 之后，到 / ? # 或端口为止；换不了时照原样 */
private fun recodeHost(url: String, convert: (String) -> String): String {
    val protocol = PROTOCOL.find(url)?.value
    if (protocol != null && protocol !in RECODED_PROTOCOLS) return url
    val afterProtocol = protocol?.length ?: 0
    if (!url.startsWith("//", afterProtocol)) return url
    val hostStart = afterProtocol + 2
    val hostEnd = url.indexOfAny(charArrayOf('/', '?', '#'), hostStart).takeIf { it >= 0 } ?: url.length
    val auth = url.lastIndexOf('@', hostEnd - 1).takeIf { it >= hostStart }
    val nameStart = auth?.plus(1) ?: hostStart
    val nameEnd = url.indexOf(':', nameStart).takeIf { it in nameStart until hostEnd } ?: hostEnd
    if (nameEnd <= nameStart) return url
    val converted = try {
        convert(url.substring(nameStart, nameEnd))
    } catch (_: IllegalArgumentException) {
        return url
    }
    return url.substring(0, nameStart) + converted + url.substring(nameEnd)
}

/** 照 mdurl.decode：一串 %XX 按 UTF-8 解开，解不开的换成替换字符，单字节的 [KEEP_ESCAPED] 照原样 */
private fun percentDecode(text: String): String = PERCENT_RUN.replace(text) { run ->
    val bytes = run.value.chunked(3).map { it.substring(1).toInt(16) }
    buildString {
        var i = 0
        while (i < bytes.size) {
            val b1 = bytes[i]
            val take = when {
                b1 < 0x80 -> 1
                b1 and 0xE0 == 0xC0 -> 2
                b1 and 0xF0 == 0xE0 -> 3
                b1 and 0xF8 == 0xF0 -> 4
                else -> 0
            }
            if (take == 1) {
                val c = b1.toChar()
                if (c in KEEP_ESCAPED) append('%').append(hex(b1)) else append(c)
                i++
                continue
            }
            val tail = if (take > 1 && i + take <= bytes.size) bytes.subList(i + 1, i + take) else null
            if (tail == null || tail.any { it and 0xC0 != 0x80 }) {
                append('�')
                i++
                continue
            }
            val code = when (take) {
                2 -> (b1 shl 6 and 0x7C0) or (tail[0] and 0x3F)
                3 -> (b1 shl 12 and 0xF000) or (tail[0] shl 6 and 0xFC0) or (tail[1] and 0x3F)
                else -> (b1 shl 18 and 0x1C0000) or (tail[0] shl 12 and 0x3F000) or (tail[1] shl 6 and 0xFC0) or (tail[2] and 0x3F)
            }
            val valid = when (take) {
                2 -> code >= 0x80
                3 -> code >= 0x800 && code !in 0xD800..0xDFFF
                else -> code in 0x10000..0x10FFFF
            }
            if (valid) appendCodePoint(code) else repeat(take) { append('�') }
            i += take
        }
    }
}

/** 照 mdurl.encode：已经是 %XX 的照原样，字母、数字和 [URL_SAFE] 照原样，其余按 UTF-8 编成 %XX，落单的代理字符编成替换字符 */
private fun percentEncode(text: String): String = buildString {
    var i = 0
    while (i < text.length) {
        val c = text[i]
        when {
            c == '%' && i + 2 < text.length && text[i + 1].isHexDigit() && text[i + 2].isHexDigit() -> {
                append(text, i, i + 3)
                i += 3
                continue
            }
            c.code < 0x80 -> if (c.isAsciiLetterOrDigit() || c in URL_SAFE) append(c) else append('%').append(hex(c.code))
            c.isHighSurrogate() && i + 1 < text.length && text[i + 1].isLowSurrogate() -> {
                append(percentEncodeComponent(text.substring(i, i + 2)))
                i += 2
                continue
            }
            c.isSurrogate() -> append("%EF%BF%BD")
            else -> append(percentEncodeComponent(c.toString()))
        }
        i++
    }
}

private fun hex(value: Int) = "%02X".format(value)

private fun Char.isAsciiLetterOrDigit() = this in 'a'..'z' || this in 'A'..'Z' || this in '0'..'9'

private fun Char.isHexDigit() = this in '0'..'9' || this in 'a'..'f' || this in 'A'..'F'
