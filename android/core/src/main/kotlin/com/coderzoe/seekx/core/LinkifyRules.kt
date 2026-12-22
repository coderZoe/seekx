package com.coderzoe.seekx.core

import java.util.regex.Pattern

/** 站点发帖编辑器的 linkify 认链接的规则：照 linkify-it 4.0.1 的 re.js 和 test、match，用编辑器的设置（不认 IP 和 ftp:、mailto:，nsapp: 当 http:，站点的顶级域名表，@名字）；JavaScript 里展开的 Unicode 字符类换成 Java 的 \p{Z}、\p{P}、\p{Cc} */
internal object LinkifyRules {
    /** 认出的一处：schema 是认出它的前缀（不带协议的网址为空），start 到 end 是它在原文里的位置，text 是原文，url 是它指向的地址 */
    class Found(val schema: String, val start: Int, val end: Int, val text: String, val url: String)

    private const val ZPCC = "[\\p{Z}\\p{P}\\p{Cc}]"
    private const val ZCC = "[\\p{Z}\\p{Cc}]"
    private const val SEPARATORS = "[><｜]"
    private const val PSEUDO_LETTER = "[^><｜\\p{Z}\\p{P}\\p{Cc}]"
    private const val AUTH = "(?:(?:(?!$ZCC|[@/\\[\\]()]).)+@)?"
    private const val PORT = "(?::(?:6(?:[0-4]\\d{3}|5(?:[0-4]\\d{2}|5(?:[0-2]\\d|3[0-5])))|[1-5]?\\d{1,4}))?"
    private const val HOST_TERMINATOR = "(?=\\z|$SEPARATORS|$ZPCC)(?!-|_|:\\d|\\.-|\\.(?!\\z|$ZPCC))"
    private const val PATH = "(?:[/?#](?:" +
        "(?!$ZCC|$SEPARATORS|[()\\[\\]{}.,\"'?!\\-;])." +
        "|\\[(?:(?!$ZCC|\\]).)*\\]" +
        "|\\((?:(?!$ZCC|[)]).)*\\)" +
        "|\\{(?:(?!$ZCC|[}]).)*\\}" +
        "|\"(?:(?!$ZCC|[\"]).)+\"" +
        "|'(?:(?!$ZCC|[']).)+'" +
        "|'(?=$PSEUDO_LETTER|[-])" +
        "|\\.{2,}[a-zA-Z0-9%/&]" +
        "|\\.(?!$ZCC|[.]|\\z)" +
        "|-+" +
        "|,(?!$ZCC|\\z)" +
        "|;(?!$ZCC|\\z)" +
        "|!+(?!$ZCC|[!]|\\z)" +
        "|\\?(?!$ZCC|[?]|\\z)" +
        ")+|/)?"
    private const val XN = "xn--[a-z0-9\\-]{1,59}"
    private const val DOMAIN_ROOT = "(?:$XN|$PSEUDO_LETTER{1,63})"
    /**
     * 域名的一级。规则本来是三选一，`xn--` 开头的一级常常有两种都对得上，一串这样的域名对不上时要把每种组合都试一遍，级数每多一级时间翻一倍；
     * 这里让后两种在第一种已经对得上整级时不再试，认出的一样
     */
    private const val DOMAIN = "(?:$XN|(?!$XN(?!-|$PSEUDO_LETTER))(?:$PSEUDO_LETTER|$PSEUDO_LETTER(?:-|$PSEUDO_LETTER){0,61}$PSEUDO_LETTER))"
    private const val HOST = "(?:(?:(?:(?:$DOMAIN)\\.)*$DOMAIN))"
    private const val TLDS = "$SITE_TLDS|$XN"

    /** 带前缀的链接从哪里开始：前缀前面是开头，或者不是下划线的空白、标点、控制字符、><｜ */
    private const val SCHEMAS = "(^|(?!_)(?:$SEPARATORS|$ZPCC))(http:|https:|//|nsapp:|@)"

    /** 不带协议的网址：前面不能紧挨着 . : / - _ @，后面是站点表里的顶级域名 */
    private const val FUZZY_LINK = "(^|(?![.:/\\-_@])(?:[\$+<=>^`|｜]|$ZPCC))" +
        "((?![\$+<=>^`|｜])(?:(?:(?:$DOMAIN)\\.)+(?:$TLDS))$PORT$HOST_TERMINATOR$PATH)"

    /** 先粗看一眼有没有可能是不带协议的网址 */
    private const val FUZZY_HINT = "localhost|www\\.|\\.\\d{1,3}\\.|(?:\\.(?:$TLDS)(?:$ZPCC|>|\\z))"

    /** http:、https:、nsapp: 后面的部分 */
    private const val HTTP_TAIL = "^//$AUTH$HOST$PORT$HOST_TERMINATOR$PATH"

    /** // 后面的部分，不认只有一级的域名 */
    private const val SLASHES_TAIL = "^$AUTH(?:localhost|(?:(?:$DOMAIN)\\.)+$DOMAIN_ROOT)$PORT$HOST_TERMINATOR$PATH"

    /** @ 后面的名字，照站点编辑器加的那条 */
    private val MENTION_NAME = Regex("^[\\u4e00-\\u9fa5a-zA-Z0-9-]{2,15}")

    private const val MENTION_URL = NodeSeek.BASE_URL + MENTION_PATH

    private val schemas by lazy { compile(SCHEMAS) }
    private val fuzzyLink by lazy { compile(FUZZY_LINK) }
    private val fuzzyHint by lazy { compile(FUZZY_HINT) }
    private val httpTail by lazy { compile(HTTP_TAIL) }
    private val slashesTail by lazy { compile(SLASHES_TAIL) }

    /** text 里认出的全部链接，按先后；每认出一处，从它后面接着认，开头的规则对接着的那段重新算 */
    fun match(text: String): List<Found> {
        val found = mutableListOf<Found>()
        var shift = 0
        var tail = text
        while (true) {
            val hit = first(tail) ?: break
            found += Found(hit.schema, hit.start + shift, hit.end + shift, hit.text, hit.url)
            tail = tail.substring(hit.end)
            shift += hit.end
        }
        return found
    }

    /** 最靠前的一处：先找带前缀的，再看不带协议的网址是不是更靠前 */
    private fun first(text: String): Found? {
        if (text.isEmpty()) return null
        var schema = ""
        var start = -1
        var end = -1
        val search = schemas.matcher(text)
        var from = 0
        while (from <= text.length && search.find(from)) {
            val name = search.group(2).lowercase()
            val length = validate(text, name, search.end())
            if (length > 0) {
                schema = name
                start = search.start() + search.group(1).length
                end = search.end() + length
                break
            }
            from = search.end()
        }
        val hint = fuzzyHint.matcher(text)
        if (hint.find() && (start < 0 || hint.start() < start)) {
            val link = fuzzyLink.matcher(text)
            if (link.find()) {
                val linkStart = link.start() + link.group(1).length
                if (start < 0 || linkStart < start) {
                    schema = ""
                    start = linkStart
                    end = link.end()
                }
            }
        }
        if (start < 0) return null
        val raw = text.substring(start, end)
        return Found(schema, start, end, raw, normalize(schema, raw))
    }

    /** 前缀后面 pos 起能接上多长，接不上为 0 */
    private fun validate(text: String, schema: String, pos: Int): Int = when (schema) {
        "http:", "https:", "nsapp:" -> lengthAt(httpTail, text, pos)
        "//" -> {
            val length = lengthAt(slashesTail, text, pos)
            if (length > 0 && pos >= 3 && (text[pos - 3] == ':' || text[pos - 3] == '/')) 0 else length
        }
        "@" -> mentionLength(text, pos)
        else -> 0
    }

    /** 站点加的 @ 规则：名字 2 到 15 个字；判断"前面又是 @"时网页的下标用错了地方，照它的写法 */
    private fun mentionLength(text: String, pos: Int): Int {
        val tail = text.substring(pos)
        val name = MENTION_NAME.find(tail)?.value ?: return 0
        if (pos >= 2 && tail.getOrNull(pos - 2) == '@') return 0
        return name.length
    }

    private fun normalize(schema: String, raw: String): String = when (schema) {
        "" -> "http://$raw"
        "@" -> MENTION_URL + percentEncodeComponent(raw.removePrefix("@"))
        else -> raw
    }

    private fun lengthAt(pattern: Pattern, text: String, pos: Int): Int {
        val matcher = pattern.matcher(text.substring(pos))
        return if (matcher.lookingAt()) matcher.end() else 0
    }

    private fun compile(regex: String): Pattern = Pattern.compile(regex, Pattern.CASE_INSENSITIVE or Pattern.UNICODE_CASE)
}
