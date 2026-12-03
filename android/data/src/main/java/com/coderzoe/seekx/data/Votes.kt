package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.VoteInfo

/** 帖子里的投票：看结果、投票，发帖或回复时新建投票。站点拒绝时抛出 SiteRefusal */
class Votes internal constructor(private val site: SiteClient) {
    suspend fun load(id: Long): VoteInfo = site.read(NodeSeek.voteUrl(id), parse = NodeSeek::parseVote)

    /** 投票，返回投票后的结果。投了不能改 */
    suspend fun cast(id: Long, optionIds: List<Long>): VoteInfo {
        NodeSeek.checkAccepted(site.post(NodeSeek.castVoteRequest(optionIds)))
        return load(id)
    }

    /** 新建投票，返回投票编号，插进正文后发出才会显示。建了不能改 */
    suspend fun create(title: String, multiple: Boolean, isPublic: Boolean, options: List<String>): Long =
        NodeSeek.parseCreatedVote(site.post(NodeSeek.createVoteRequest(title, multiple, isPublic, options)))
}
