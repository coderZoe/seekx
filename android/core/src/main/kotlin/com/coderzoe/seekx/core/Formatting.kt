package com.coderzoe.seekx.core

/** 输入框里的文字和选中范围，start 等于 end 时是光标的位置 */
data class EditorText(val text: String, val start: Int, val end: Int)

/** 网页编辑器工具栏上改写文字的按钮；Details、Tabs 是 NodeSeek X 脚本加的折叠块和标签页，站点的帖子认这两种写法；InlineCode 是签名这种只有一行的地方用的行内代码 */
enum class Format { Bold, Italic, Strike, Heading, Quote, Bullets, Numbers, Link, Image, Code, InlineCode, Table, Divider, Details, Tabs }

/** 工具栏按钮写入的内容，和网页编辑器一致；没选中文字时把光标放在标记中间 */
internal object Formatting {
    private const val URL_PLACEHOLDER = "https://"
    private val HEADING = Regex("^(#+) ")
    private val QUOTE = Regex("^> ")
    private val BULLET = Regex("^- ")
    private val NUMBER = Regex("^\\d+\\. ")
    private const val TABLE = "\n|表头A|表头B|\n|---|---|\n|内容A|内容B|\n\n"
    private const val DIVIDER = "\n---\n"
    private const val FOLD_TITLE = "折叠标题"
    private const val FOLD_BODY = "内容"
    private val TABS = listOf("标签一" to "内容一", "标签二" to "内容二")

    fun apply(edit: EditorText, format: Format): EditorText = when (format) {
        Format.Bold -> surround(edit, "**")
        Format.Italic -> surround(edit, "*")
        Format.Strike -> surround(edit, "~~")
        Format.Code -> surround(edit, "\n```\n", "\n```\n")
        Format.InlineCode -> surround(edit, "`")
        Format.Link -> link(edit, "[", "link text")
        Format.Image -> link(edit, "![", "image")
        Format.Heading -> heading(edit)
        Format.Quote -> toggleLines(edit, QUOTE) { "> " }
        Format.Bullets -> toggleLines(edit, BULLET) { "- " }
        Format.Numbers -> toggleLines(edit, NUMBER) { index -> "${index + 1}. " }
        Format.Table -> insertAtCursor(edit, TABLE)
        Format.Divider -> insertAtCursor(edit, DIVIDER)
        Format.Details -> details(edit)
        Format.Tabs -> tabs(edit)
    }

    /** 提示块：`> [!类型]`，能折叠的后面带 + 或 −，下一行 `> `，光标停在这里；选中了文字就一行行放进块里，并保持选中 */
    fun alert(edit: EditorText, kind: AlertKind, fold: AlertFold): EditorText {
        val sign = when (fold) {
            AlertFold.Fixed -> ""
            AlertFold.Open -> "+"
            AlertFold.Closed -> "-"
        }
        val head = "> [!${kind.key}]$sign\n"
        val selected = edit.text.substring(edit.start, edit.end)
        val body = if (selected.isEmpty()) "> " else selected.lines().joinToString("\n") { "> $it" }
        return block(edit, head + body, head.length + if (selected.isEmpty()) body.length else 0, head.length + body.length)
    }

    /** 折叠块：选中"折叠标题"，接着打字就换成自己的标题；选中了文字就把它们当内容 */
    private fun details(edit: EditorText): EditorText {
        val body = edit.text.substring(edit.start, edit.end).ifEmpty { FOLD_BODY }
        val head = "::: details "
        return block(edit, "$head$FOLD_TITLE\n$body\n:::", head.length, head.length + FOLD_TITLE.length)
    }

    /** 标签页：两个标签，外面一层四个冒号、里面每个标签三个冒号，选中第一个标签名 */
    private fun tabs(edit: EditorText): EditorText {
        val head = ":::: tabs\n::: tab-item "
        val snippet = TABS.joinToString("\n", prefix = ":::: tabs\n", postfix = "\n::::") { (title, body) -> "::: tab-item $title\n$body\n:::" }
        return block(edit, snippet, head.length, head.length + TABS.first().first.length)
    }

    /** 一整块内容替换选中的文字，前后各空一行；selectStart、selectEnd 是插入后在这一块里选中的范围，两者相等时是光标 */
    private fun block(edit: EditorText, snippet: String, selectStart: Int, selectEnd: Int): EditorText {
        val before = edit.text.substring(0, edit.start)
        val after = edit.text.substring(edit.end)
        val lead = "\n".repeat(if (before.isEmpty()) 0 else (2 - before.takeLastWhile { it == '\n' }.length).coerceAtLeast(0))
        val trail = "\n".repeat(if (after.isEmpty()) 0 else (2 - after.takeWhile { it == '\n' }.length).coerceAtLeast(0))
        val offset = before.length + lead.length
        return EditorText(before + lead + snippet + trail + after, offset + selectStart, offset + selectEnd)
    }

    /** 用一段内容替换选中的文字，光标放在它后面。表情和上传的图片这样插入 */
    fun insert(edit: EditorText, snippet: String): EditorText {
        val text = edit.text.replaceRange(edit.start, edit.end, snippet)
        val cursor = edit.start + snippet.length
        return EditorText(text, cursor, cursor)
    }

    /** 用标记包住选中的文字并保持选中；没选中时插入一对标记，光标放在中间 */
    private fun surround(edit: EditorText, prefix: String, suffix: String = prefix): EditorText {
        val selected = edit.text.substring(edit.start, edit.end)
        val text = edit.text.replaceRange(edit.start, edit.end, prefix + selected + suffix)
        val start = edit.start + prefix.length
        return EditorText(text, start, start + selected.length)
    }

    /** 链接和图片：文字是选中的内容或者占位文字，选中网址部分，接着就能输入网址 */
    private fun link(edit: EditorText, prefix: String, placeholder: String): EditorText {
        val label = edit.text.substring(edit.start, edit.end).ifEmpty { placeholder }
        val inserted = "$prefix$label]($URL_PLACEHOLDER)"
        val text = edit.text.replaceRange(edit.start, edit.end, inserted)
        val urlStart = edit.start + prefix.length + label.length + 2
        return EditorText(text, urlStart, urlStart + URL_PLACEHOLDER.length)
    }

    /** 光标所在行在"# "、"## "、没有标题之间切换 */
    private fun heading(edit: EditorText): EditorText {
        val lineStart = lineStart(edit.text, edit.start)
        val current = HEADING.find(edit.text.substring(lineStart))?.value
        val next = when (current?.trim()?.length) {
            null -> "# "
            1 -> "## "
            else -> ""
        }
        return replaceHead(edit, lineStart, current.orEmpty(), next)
    }

    /** 给选中的每一行加上或去掉行首标记（没选中时只改光标所在行）：有一行已经带着就全部去掉，否则全部加上；head 按行号生成 */
    private fun toggleLines(edit: EditorText, pattern: Regex, head: (Int) -> String): EditorText {
        val first = lineStart(edit.text, edit.start)
        val last = lineEnd(edit.text, edit.end)
        val lines = edit.text.substring(first, last).split('\n')
        val remove = lines.any { pattern.containsMatchIn(it) }
        val changed = lines.mapIndexed { index, line ->
            val bare = pattern.find(line)?.let { line.substring(it.value.length) } ?: line
            if (remove) bare else head(index) + bare
        }.joinToString("\n")
        val text = edit.text.replaceRange(first, last, changed)
        return if (edit.start == edit.end) {
            val cursor = (edit.start + changed.length - (last - first)).coerceIn(first, first + changed.length)
            EditorText(text, cursor, cursor)
        } else {
            EditorText(text, first, first + changed.length)
        }
    }

    private fun replaceHead(edit: EditorText, lineStart: Int, current: String, next: String): EditorText {
        val text = edit.text.replaceRange(lineStart, lineStart + current.length, next)
        val shift = next.length - current.length
        fun moved(position: Int) = if (position < lineStart + current.length) lineStart + next.length else position + shift
        return EditorText(text, moved(edit.start), moved(edit.end))
    }

    /** 表格和分割线插在光标处，替换选中的文字 */
    private fun insertAtCursor(edit: EditorText, snippet: String) = insert(EditorText(edit.text, edit.end, edit.end), snippet)

    private fun lineStart(text: String, position: Int) = text.lastIndexOf('\n', position - 1) + 1

    private fun lineEnd(text: String, position: Int) = text.indexOf('\n', position).let { if (it < 0) text.length else it }
}
