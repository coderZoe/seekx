package com.coderzoe.seekx.feature.post

import com.coderzoe.seekx.core.Block
import com.coderzoe.seekx.core.Comment
import com.coderzoe.seekx.core.Inline
import com.coderzoe.seekx.core.ReadLimit
import com.coderzoe.seekx.core.ReplyEntry
import com.coderzoe.seekx.data.BlockList

/** 帖子页列表的一行。一层楼拆成多行，长帖滚动时只渲染屏幕上的部分 */
internal sealed interface PostRow {
    val key: String
    val contentType: Any get() = this::class

    data object PreviousPages : PostRow {
        override val key = "previous"
    }

    /** 标题区：award 是精品，locked 是只读，readLimit 是要多少级才能看 */
    data class Title(
        val title: String?,
        val categoryName: String?,
        val award: Boolean,
        val locked: Boolean,
        val readLimit: ReadLimit?,
        val views: Int?,
        val comments: Int?,
        val collections: Int,
    ) : PostRow {
        override val key = "title"
    }

    /** 热门回复的小标题 */
    data object HotTitle : PostRow {
        override val key = "hot-title"
    }

    /** 楼层列表上面的小标题：平常是"全部回复"和回复数，只看楼主时是"楼主的回复"，不写数 */
    data class AllTitle(val text: String, val count: Int?) : PostRow {
        override val key = "all-title"
    }

    /** 打开或关掉只看楼主时，主楼下面代替楼层的占位，见 [OnlyOp.switching] */
    data object Switching : PostRow {
        override val key = "switching"
    }

    data object End : PostRow {
        override val key = "end"
    }
}

/** 属于某一层楼的行 */
internal sealed interface FloorRow : PostRow {
    val id: FloorId

    /** 这一行是一层楼最上面的一行，跳到这一层时停在它上面 */
    val opensFloor: Boolean get() = false

    /** 这一行是楼层的最后一行，并且下面紧跟着别的楼层或热门回复的小标题，下面画分隔线 */
    val divider: Boolean get() = false

    data class Head(val comment: Comment, override val id: FloorId) : FloorRow {
        override val key = "$id-head"
        override val opensFloor get() = true
    }

    /** 屏蔽的人的楼层选了折叠时，代替整层的一行"已屏蔽的回复 · #N"；open 是点开了，下面照常接着这一层 */
    data class Folded(val open: Boolean, override val id: FloorId, val separated: Boolean) : FloorRow {
        override val key = "$id-folded"
        override val opensFloor get() = true
        override val divider get() = !open && separated
    }

    /** targets 是这一段开头要标出的楼层，只有分别回复多层时才有；first 和 last 表示这是楼层的第一块和最后一块内容 */
    data class Content(
        val block: Block,
        val targets: List<Int>,
        val first: Boolean,
        val last: Boolean,
        override val id: FloorId,
        override val key: String,
    ) : FloorRow {
        override val contentType: Any get() = block::class
    }

    /** 一楼正文下面的交易风险提醒，text 是网页上的原文 */
    data class RiskAlert(val text: String, override val id: FloorId) : FloorRow {
        override val key = "$id-risk"
    }

    /** 正文下面的签名，作者没设签名、或者没登录站点不给时，没有这一行 */
    data class Signature(val inlines: List<Inline>, override val id: FloorId) : FloorRow {
        override val key = "$id-signature"
    }

    /** 分别回复多层时，开头不是段落的一段前面单独一行标出回复的楼层 targets；first 表示这是楼层的第一行内容 */
    data class Marks(val targets: List<Int>, val first: Boolean, override val id: FloorId, override val key: String) : FloorRow

    /** separated 表示下面紧跟着别的楼层或热门回复的小标题，要用分隔线隔开 */
    data class Foot(
        val comment: Comment,
        val replyCount: Int,
        val expanded: Boolean,
        override val id: FloorId,
        val separated: Boolean,
    ) : FloorRow {
        override val key = "$id-foot"
        override val divider get() = !expanded && separated
    }

    /** folded 是折着显示的回复（屏蔽的人的）的楼层号 */
    data class Replies(val entries: List<ReplyEntry>, val folded: Set<Int>, val hasMoreAfter: Boolean, override val id: FloorId, val separated: Boolean) : FloorRow {
        override val key = "$id-replies"
        override val divider get() = separated
    }
}

/**
 * 帖子里一层楼怎么显示：作者没被屏蔽的照常；被屏蔽的，folding 为 false 时不在列表里（和网页一样），为 true 时折成一行，unfolded 里点开了的照常显示
 */
internal class FloorVisibility(private val blocks: BlockList, private val folding: Boolean, private val unfolded: Set<Int>) {
    /** 作者被屏蔽了 */
    fun blocked(comment: Comment): Boolean = blocks.hides(comment.author.user.uid)

    /** 列表里有这一层：照常显示，或者折着 */
    fun listed(comment: Comment): Boolean = folding || !blocked(comment)

    /** 这一层的内容看得到：作者没被屏蔽，或者折着但点开了 */
    fun open(comment: Comment): Boolean = !blocked(comment) || (folding && comment.floor in unfolded)
}

/** 把已加载的内容拍平成列表的行：标题、主楼、热门回复、其余楼层，屏蔽的人的楼层照 visibility 不显示或折着；riskAlert 是一楼正文下面的交易风险提醒；onlyOp 为 true 时只看楼主（[OnlyOp]），switching 为 true 时主楼下面只有一块占位；signatures 为 false 时不要签名那几行 */
internal fun buildRows(content: PostContent, visibility: FloorVisibility, onlyOp: Boolean, switching: Boolean, riskAlert: String?, signatures: Boolean): List<PostRow> =
    allRows(content, visibility, onlyOp, switching, riskAlert).let { rows -> if (signatures) rows else rows.filterNot { it is FloorRow.Signature } }

private fun allRows(content: PostContent, visibility: FloorVisibility, onlyOp: Boolean, switching: Boolean, riskAlert: String?): List<PostRow> = buildList {
    val floorShown = { comment: Comment -> visibility.listed(comment) && comment.shownWhen(onlyOp) }
    val atStart = content.firstPage == 1
    val first = content.comments.firstOrNull()?.takeIf { it.floor == 0 }
    if (atStart) {
        add(
            PostRow.Title(
                content.title, content.categoryName, content.award, content.locked, content.readLimit,
                content.views, content.floorCount, content.collectionCount,
            ),
        )
    } else if (!switching) {
        add(PostRow.PreviousPages)
    }
    if (switching) {
        first?.takeIf(floorShown)?.let { addFloor(it, hot = false, content, visibility, separated = true, riskAlert) }
        add(PostRow.Switching)
        return@buildList
    }
    val hot = if (onlyOp) emptyList() else content.hot.filter(visibility::listed)
    val showHot = atStart && hot.isNotEmpty()
    val others = content.comments.drop(if (first == null) 0 else 1).filter(floorShown)
    val opTitled = onlyOp && atStart
    first?.takeIf(floorShown)?.let { addFloor(it, hot = false, content, visibility, separated = showHot || (!opTitled && others.isNotEmpty()), riskAlert) }
    if (showHot) {
        add(PostRow.HotTitle)
        hot.forEachIndexed { index, comment -> addFloor(comment, hot = true, content, visibility, separated = index < hot.lastIndex) }
        add(PostRow.AllTitle("全部回复", content.floorCount))
    }
    if (opTitled) add(PostRow.AllTitle("楼主的回复", null))
    others.forEachIndexed { index, comment -> addFloor(comment, hot = false, content, visibility, separated = index < others.lastIndex) }
    add(PostRow.End)
}

/** 帖子里的一张图：在第 floor 层，url 是图的地址 */
internal data class FloorImage(val floor: Int, val url: String)

/** 列表里显示着的楼层里的图片，从第 from 层开始，不含表情，按楼层从上到下；只看楼主时只有楼主的。热门回复在下面的楼层里也有，按楼层只算一次 */
internal fun galleryImages(content: PostContent, visibility: FloorVisibility, onlyOp: Boolean, from: Int): List<FloorImage> =
    content.comments.filter { it.floor >= from && visibility.open(it) && it.shownWhen(onlyOp) }.flatMap { comment -> comment.body.images.map { FloorImage(comment.floor, it.url) } }

/** 一层楼的行：屏蔽的人的楼层先是折着的那一行，没点开就只有这一行；楼层下面的回复照 visibility 不显示或折着 */
private fun MutableList<PostRow>.addFloor(
    comment: Comment,
    hot: Boolean,
    content: PostContent,
    visibility: FloorVisibility,
    separated: Boolean,
    riskAlert: String? = null,
) {
    val id = FloorId(comment.floor, hot)
    if (visibility.blocked(comment)) {
        val open = visibility.open(comment)
        add(FloorRow.Folded(open, id, separated))
        if (!open) return
    }
    add(FloorRow.Head(comment, id))
    val parts = floorParts(comment)
    parts.forEachIndexed { index, (block, targets) ->
        val key = "$id-$index"
        add(if (block == null) FloorRow.Marks(targets, index == 0, id, key) else FloorRow.Content(block, targets, index == 0, index == parts.lastIndex, id, key))
    }
    riskAlert?.let { add(FloorRow.RiskAlert(it, id)) }
    if (comment.signature.isNotEmpty()) add(FloorRow.Signature(comment.signature, id))
    val entries = content.replies[comment.floor].orEmpty().filter { visibility.listed(it.comment) }
    val expanded = id in content.expanded
    add(FloorRow.Foot(comment, entries.size, expanded, id, separated))
    if (expanded) {
        val folded = entries.filter { visibility.blocked(it.comment) }.mapTo(HashSet()) { it.comment.floor }
        add(FloorRow.Replies(entries, folded, content.hasMoreAfter, id, separated))
    }
}

/** 一层楼的内容：每一块和它开头要标出的楼层，段落开头的标在段落前面，别的块开头时单独占一行（这一行的块为 null） */
private fun floorParts(comment: Comment): List<Pair<Block?, List<Int>>> = comment.body.sections.flatMap { section ->
    val targets = if (comment.body.interleaved) section.shownTargets.map { it.floor } else emptyList()
    when {
        targets.isEmpty() -> section.blocks.map { it to emptyList() }
        section.blocks.firstOrNull() is Block.Paragraph -> section.blocks.mapIndexed { index, block -> block to if (index == 0) targets else emptyList() }
        else -> listOf(null to targets) + section.blocks.map { it to emptyList() }
    }
}

/** 每一行对应的楼层，用于显示看到第几层。热门回复不算位置，沿用它前面的楼层 */
internal fun floorPositions(rows: List<PostRow>): IntArray {
    var current = 0
    return IntArray(rows.size) { index ->
        val row = rows[index]
        if (row is FloorRow && !row.id.hot) current = row.id.floor
        current
    }
}
