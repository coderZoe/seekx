package com.coderzoe.seekx.core

enum class ReplyKind { Reply, Quote }

/** 某层收到的一条回复：preview 是对这层说的那段，alsoFloors 是同一段同时回复的其他楼层 */
data class ReplyEntry(val comment: Comment, val kind: ReplyKind, val preview: List<Inline>, val alsoFloors: List<Int>)

/** 由已加载的楼层算出每层收到的回复，楼主那层不计 */
internal fun collectReplies(comments: List<Comment>): Map<Int, List<ReplyEntry>> {
    val replies = mutableMapOf<Int, MutableList<ReplyEntry>>()
    comments.distinctBy { it.floor }.sortedBy { it.floor }.forEach { comment ->
        val body = comment.body
        val replied = body.replyTargets.map { it.floor }
        body.replyTargets.forEach { target ->
            val sections = if (body.interleaved) body.sections.filter { target in it.targets } else body.sections
            val others = if (body.interleaved) emptyList() else replied - target.floor
            replies.getOrPut(target.floor) { mutableListOf() } += ReplyEntry(comment, ReplyKind.Reply, sections.ownPreview(), others)
        }
        (body.quotedFloors - replied.toSet() - OP_FLOOR).forEach { floor ->
            replies.getOrPut(floor) { mutableListOf() } += ReplyEntry(comment, ReplyKind.Quote, body.sections.ownPreview(), emptyList())
        }
    }
    return replies
}

/** 评论者自己写的内容 */
private fun List<ReplySection>.ownPreview() = ownBlocks().flatInlines()
