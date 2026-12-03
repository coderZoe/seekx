package com.coderzoe.seekx.core

import org.jsoup.nodes.Element
import org.jsoup.nodes.TextNode

/** 代码里一个词是哪一类：站点用 highlight.js 给帖子里的代码标了记号，网页的样式表按这几类上色，同一类一种颜色（2026-11-23 核对网页，配色是 Atom One） */
enum class CodeToken {
    /** 注释、引文 */
    Comment,

    /** 关键字 */
    Keyword,

    /** 标签名、章节标题、删掉的行 */
    Tag,

    /** true、null 这类字面量 */
    Literal,

    /** 字符串、正则、加上的行 */
    String,

    /** 键名、变量、类型、数字 */
    Variable,

    /** 函数名、列表符号、链接、元信息 */
    Title,

    /** 内置的函数和类型、类名 */
    BuiltIn,
}

/**
 * 读站点代码块里 highlight.js 的记号（`hljs-` 开头的 class），把代码切成带种类的文字段，照网页样式表的规则：
 * 记号套着记号时里面的说了算；参数、运算符这些网页不上色的记号跟着外面的；斜体、加粗、下划线往里传
 */
internal object CodeHighlight {
    private const val MARK_PREFIX = "hljs-"

    /** 记号对应的种类，照网页样式表里每种颜色那条规则列出的记号 */
    private val TOKENS: Map<String, CodeToken> = mapOf(
        CodeToken.Comment to listOf("comment", "quote"),
        CodeToken.Keyword to listOf("keyword", "doctag", "formula"),
        CodeToken.Tag to listOf("name", "section", "selector-tag", "deletion", "subst"),
        CodeToken.Literal to listOf("literal"),
        CodeToken.String to listOf("string", "regexp", "addition", "attribute"),
        CodeToken.Variable to listOf("attr", "variable", "template-variable", "type", "number", "selector-class", "selector-attr", "selector-pseudo"),
        CodeToken.Title to listOf("title", "symbol", "bullet", "link", "meta", "selector-id"),
        CodeToken.BuiltIn to listOf("built_in"),
    ).flatMap { (token, marks) -> marks.map { it to token } }.toMap()

    /** 网页上是斜体的记号 */
    private val ITALIC = setOf("comment", "quote", "emphasis")

    /** 网页上加粗的记号 */
    private const val BOLD = "strong"

    /** 网页上带下划线的记号 */
    private const val UNDERLINE = "link"

    /** 类名：title 带着 class_（`hljs-title class_`）或者在 class 记号里面时，网页用内置类型的颜色 */
    private const val TITLE = "title"
    private const val CLASS_NAME = "class_"
    private const val CLASS = "class"

    /** 一段文字所在的位置套着的记号叠出来的样子 */
    private data class Style(
        val token: CodeToken? = null,
        val italic: Boolean = false,
        val bold: Boolean = false,
        val underline: Boolean = false,
        val inClass: Boolean = false,
    )

    fun parse(code: Element): List<CodeRun> {
        val runs = mutableListOf<CodeRun>()
        collect(code, Style(), runs)
        return trimEnd(runs)
    }

    private fun collect(parent: Element, style: Style, runs: MutableList<CodeRun>) {
        for (node in parent.childNodes()) {
            when (node) {
                is TextNode -> append(runs, CodeRun(node.wholeText, bold = style.bold, italic = style.italic, underline = style.underline, token = style.token))
                is Element -> collect(node, style.inside(node.classNames()), runs)
            }
        }
    }

    private fun Style.inside(classes: Set<String>): Style {
        val mark = classes.firstOrNull { it.startsWith(MARK_PREFIX) }?.removePrefix(MARK_PREFIX) ?: return this
        val className = mark == TITLE && (CLASS_NAME in classes || inClass)
        return Style(
            token = if (className) CodeToken.BuiltIn else TOKENS[mark] ?: token,
            italic = italic || mark in ITALIC,
            bold = bold || mark == BOLD,
            underline = underline || mark == UNDERLINE,
            inClass = inClass || mark == CLASS,
        )
    }

    /** 和前一段样子一样就接在它后面 */
    private fun append(runs: MutableList<CodeRun>, run: CodeRun) {
        if (run.text.isEmpty()) return
        val last = runs.lastOrNull()
        if (last != null && last.copy(text = run.text) == run) runs[runs.lastIndex] = last.copy(text = last.text + run.text) else runs += run
    }

    /** 去掉最后的换行：markdown-it 转出来的代码最后总带一个 */
    private fun trimEnd(runs: MutableList<CodeRun>): List<CodeRun> {
        while (runs.isNotEmpty()) {
            val last = runs.last()
            val text = last.text.trimEnd('\n')
            if (text.isNotEmpty()) {
                runs[runs.lastIndex] = last.copy(text = text)
                break
            }
            runs.removeAt(runs.lastIndex)
        }
        return runs
    }
}
