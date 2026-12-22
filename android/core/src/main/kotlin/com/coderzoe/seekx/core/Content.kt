package com.coderzoe.seekx.core


internal const val OP_FLOOR = 0
internal const val TERMINAL_LANGUAGE = "ansi"

/** 正文的块级内容，每块在列表里单独一行 */
sealed interface Block {
    data class Paragraph(val inlines: List<Inline>) : Block
    data class Heading(val level: Int, val inlines: List<Inline>) : Block

    /** 列表，start 是有序列表第一项的序号（站点照正文写的给，隔开以后接着写的列表不从 1 开始），无序列表为 null */
    data class Bullets(val start: Int?, val items: List<List<Block>>) : Block
    data class Quote(val blocks: List<Block>) : Block

    /** "引用"按钮生成的引用块，time 是站点写入的文字，格式取决于引用者的浏览器语言 */
    data class FloorQuote(val floor: Int, val name: String, val time: String, val blocks: List<Block>) : Block {
        /** 卡片里显示的原文，各块首尾相接 */
        val preview: List<Inline> by lazy { blocks.flatInlines() }
    }

    data class Code(val language: String?, val runs: List<CodeRun>) : Block {
        /** 内容是终端输出，带颜色控制符 */
        val terminal: Boolean get() = language == TERMINAL_LANGUAGE
    }

    data class Image(val url: String, val alt: String) : Block
    data class Table(val rows: List<List<TableCell>>) : Block
    data class Tabs(val tabs: List<ContentTab>) : Block

    /** 提示块（`> [!note]` 这种写法）：title 是站点写在块上的标题，作者没写时是类型的英文名；fold 是能不能折叠、一开始展开还是收起 */
    data class Alert(val kind: AlertKind, val title: String, val fold: AlertFold, val blocks: List<Block>) : Block

    /** 折叠块（`::: details 标题` 这种写法），点标题展开；open 是一开始是不是展开的 */
    data class Details(val summary: String, val open: Boolean, val blocks: List<Block>) : Block

    data object Divider : Block

    /** 站点的投票，正文里只有投票编号，内容要另外取 */
    data class Vote(val id: Long) : Block

    /** 收款码，正文里写着收款人、数额这些，付款情况要另外查 */
    data class Receive(val code: ReceiveCode) : Block
}

data class ContentTab(val title: String, val blocks: List<Block>)

/** 提示块的五种类型，key 是写法 `[!key]` 里的那个词，也是站点 HTML 里类名的后缀；title 是作者没写标题时站点显示的标题 */
enum class AlertKind(val key: String, val title: String) {
    Note("note", "Note"),
    Tip("tip", "Tip"),
    Important("important", "Important"),
    Warning("warning", "Warning"),
    Caution("caution", "Caution"),
}

/** 提示块能不能折叠：Fixed 不能；Open 能折叠、一开始展开（写法里类型后面带 +）；Closed 一开始收起（带 −） */
enum class AlertFold { Fixed, Open, Closed }

data class TableCell(val blocks: List<Block>, val header: Boolean)

/** 一段代码文字：终端输出的颜色和样式来自控制符；别的代码里 token 是站点标出来的词的种类（[CodeHighlight]），没标的为 null */
data class CodeRun(
    val text: String,
    val rgb: Int? = null,
    val background: Int? = null,
    val bold: Boolean = false,
    val italic: Boolean = false,
    val underline: Boolean = false,
    val token: CodeToken? = null,
)

/** 段落内的内容 */
sealed interface Inline {
    data class Text(
        val text: String,
        val bold: Boolean = false,
        val italic: Boolean = false,
        val strike: Boolean = false,
        val code: Boolean = false,
    ) : Inline

    data class Link(val text: String, val url: String) : Inline

    data class Mention(val name: String) : Inline

    data class FloorLink(val floor: Int) : Inline

    /** 引用块里的原文开头的回复标记 */
    data class ReplyMark(val floor: Int) : Inline

    /** 预览里正文的回复标记（"回复"按钮写的 @名字 #楼层），和编辑框里一样显示成回复标签；帖子里的回复标记按 [ReplySection] 分段，没有这个 */
    data class Reply(val target: ReplyTarget) : Inline

    /** 表情：url 也可能是带透明背景的视频，still 是它的静态图；code 是它在站点编辑器里的短代码，认不出是哪个表情时为 null */
    data class Sticker(val url: String, val code: String?, val still: String? = null) : Inline {
        /** 复制出来和纯文字里写成什么：短代码，认不出时写成"[表情]" */
        val text: String get() = code ?: UNKNOWN_STICKER_TEXT
    }

    data object LineBreak : Inline
}

data class ReplyTarget(val floor: Int, val name: String)

/** 这几段里评论者自己写的块，不含引用别的楼层和普通引用 */
internal fun List<ReplySection>.ownBlocks(): List<Block> = flatMap { it.blocks }.filterNot { it is Block.FloorQuote || it is Block.Quote }

/** 正文的一段，targets 是这段话前面的回复标记指向的楼层 */
data class ReplySection(val targets: List<ReplyTarget>, val blocks: List<Block>) {
    /** 要显示出来的目标，回复楼主不显示 */
    val shownTargets: List<ReplyTarget> by lazy { targets.filter { it.floor != OP_FLOOR } }
}

/** 一层楼的正文，按回复标记分段 */
data class CommentBody(val sections: List<ReplySection>) {
    /** 分别对不同楼层说了不同的话，这时每段要各自标出是对哪层说的 */
    val interleaved: Boolean by lazy { sections.count { it.targets.isNotEmpty() && it.blocks.isNotEmpty() } > 1 }

    val replyTargets: List<ReplyTarget> by lazy { sections.flatMap { it.shownTargets }.distinctBy { it.floor } }

    val quotedFloors: List<Int> by lazy { sections.flatMap { it.blocks }.filterIsInstance<Block.FloorQuote>().map { it.floor } }

    /** 这层正文里的图片，按阅读顺序，不含表情。引用别的楼层的卡片里只显示文字，里面的图不算 */
    val images: List<Block.Image> by lazy { sections.flatMap { it.blocks }.flatMap { it.images() } }
}

private fun Block.images(): List<Block.Image> = when (this) {
    is Block.Image -> listOf(this)
    is Block.Quote -> blocks.flatMap { it.images() }
    is Block.Bullets -> items.flatten().flatMap { it.images() }
    is Block.Table -> rows.flatten().flatMap { cell -> cell.blocks.flatMap { it.images() } }
    is Block.Tabs -> tabs.flatMap { tab -> tab.blocks.flatMap { it.images() } }
    is Block.Alert -> blocks.flatMap { it.images() }
    is Block.Details -> blocks.flatMap { it.images() }
    is Block.Paragraph, is Block.Heading, is Block.FloorQuote, is Block.Code, Block.Divider, is Block.Vote, is Block.Receive -> emptyList()
}

/** 认不出的表情在文字里写成什么 */
internal const val UNKNOWN_STICKER_TEXT = "[表情]"

/** 几块内容的纯文字，表情写成短代码 */
internal fun List<Block>.plainText(): String = flatInlines().plainText()

/** 一段行内内容的纯文字，表情写成短代码 */
@JvmName("inlinesPlainText")
internal fun List<Inline>.plainText(): String = joinedText().trim()

/** 几块内容首尾相接成一段行内内容，块和块之间换行 */
internal fun List<Block>.flatInlines(): List<Inline> = map { it.inlineText() }.joinedLines()

/** 一块里的文字：表情、链接这些行内内容照样留着，代码、图片、投票写成文字，没有字时为空 */
internal fun Block.inlineText(): List<Inline> = when (this) {
    is Block.Paragraph -> inlines
    is Block.Heading -> inlines
    is Block.Bullets -> items.map { it.flatInlines() }.joinedLines()
    is Block.Quote -> blocks.flatInlines()
    is Block.FloorQuote -> blocks.flatInlines()
    is Block.Code -> textOf(runs.joinToString("") { it.text })
    is Block.Image -> textOf("[图片]")
    is Block.Table -> rows.map { row -> row.map { it.blocks.flatInlines() }.joinedWith(Inline.Text(" ")) }.joinedLines()
    is Block.Tabs -> tabs.map { it.blocks.flatInlines() }.joinedLines()
    is Block.Alert -> listOf(textOf(title), blocks.flatInlines()).joinedLines()
    is Block.Details -> listOf(textOf(summary), blocks.flatInlines()).joinedLines()
    Block.Divider -> emptyList()
    is Block.Vote -> textOf("[投票]")
    is Block.Receive -> textOf("[收款码]")
}

/** 几行内容一行接一行，空的行去掉 */
private fun List<List<Inline>>.joinedLines(): List<Inline> = filter { it.isNotEmpty() }.joinedWith(Inline.LineBreak)

private fun List<List<Inline>>.joinedWith(gap: Inline): List<Inline> = flatMapIndexed { index, part -> if (index == 0) part else listOf(gap) + part }

private fun textOf(text: String): List<Inline> = if (text.isEmpty()) emptyList() else listOf(Inline.Text(text))

private fun List<Inline>.joinedText(): String = joinToString("") { inline ->
    when (inline) {
        is Inline.Text -> inline.text
        is Inline.Link -> inline.text
        is Inline.Mention -> "@${inline.name}"
        is Inline.FloorLink -> "#${inline.floor}"
        is Inline.ReplyMark -> ""
        is Inline.Reply -> "@${inline.target.name} #${inline.target.floor}"
        is Inline.Sticker -> inline.text
        Inline.LineBreak -> "\n"
    }
}
