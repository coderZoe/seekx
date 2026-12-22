package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject

private const val UPVOTE_TEXT = "星辰点赞"
private const val LIKE_TEXT = "投喂鸡腿"

/** 解析系统通知。这些固定文字由站点生成，认不出的格式归到 [SystemNotice.Other] */
internal object SystemNotices {
    private const val USER_LINK = "\\[([^\\]]*)\\]\\(([^)]*)\\)"
    private const val REACTION = "($UPVOTE_TEXT|$LIKE_TEXT)"

    /** 您的 [评论](…/post-1-2#3) 被用户 [名字](…/space/4) 星辰点赞 */
    private val COMMENT_REACTED = Regex("^您的 \\[[^\\]]*\\]\\(([^)]*)\\) 被用户 $USER_LINK $REACTION\\s*$")

    /** 您的帖子『[标题](…/post-1-1)』被用户 [名字](…/space/4) 投喂鸡腿 */
    private val POST_REACTED = Regex("^您的帖子『\\[(.*)\\]\\(([^)]*)\\)』被用户 $USER_LINK $REACTION\\s*$", RegexOption.DOT_MATCHES_ALL)

    /** 你关注的用户[名字](…/space/4)发布了一篇[新的帖子](…/post-1-1) */
    private val NEW_POST = Regex("^你关注的用户${USER_LINK}发布了一篇\\[[^\\]]*\\]\\(([^)]*)\\)\\s*$")

    fun parse(text: String): List<SystemNotice> = Inbox.messages(text).mapNotNull(::notice).distinctBy { it.id }

    private fun notice(json: JsonObject): SystemNotice? {
        val id = json.long("id") ?: return null
        val viewed = json.flag("viewed")
        val time = json.time("created_at")
        val content = json.str("content").orEmpty()
        COMMENT_REACTED.find(content)?.destructured?.let { (postUrl, name, userUrl, reaction) ->
            val post = Posts.link(postUrl)
            val floor = post?.floor
            val user = user(name, userUrl)
            if (floor != null && user != null) return SystemNotice.CommentReacted(id, viewed, time, user, reaction(reaction), FloorRef(post.postId, floor))
        }
        POST_REACTED.find(content)?.destructured?.let { (title, postUrl, name, userUrl, reaction) ->
            val post = Posts.link(postUrl)
            val user = user(name, userUrl)
            if (post != null && user != null) return SystemNotice.PostReacted(id, viewed, time, user, reaction(reaction), post.postId, title)
        }
        NEW_POST.find(content)?.destructured?.let { (name, userUrl, postUrl) ->
            val post = Posts.link(postUrl)
            val user = user(name, userUrl)
            if (post != null && user != null) return SystemNotice.NewPost(id, viewed, time, user, post.postId)
        }
        return SystemNotice.Other(id, viewed, time, Inbox.blocks(content, json.flag("is_markdown")))
    }

    /** 通知里链到主页的用户，链接不是用户主页时为 null */
    private fun user(name: String, url: String) = Members.spaceLink(url)?.let { SiteUser(it, name) }

    private fun reaction(text: String) = if (text == UPVOTE_TEXT) Reaction.Upvote else Reaction.Like
}
