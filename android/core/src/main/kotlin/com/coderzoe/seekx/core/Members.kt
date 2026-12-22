package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.put
import java.net.URLEncoder
import java.time.Instant

/** 一个用户的公开信息：coin 是鸡腿，posts、comments 是主题帖数和评论数，roles 是身份称号，followed 是我关注了没有，readme 是个人说明的 Markdown */
data class Member(
    val uid: Long,
    val name: String?,
    val level: Int,
    val coin: Int,
    val stardust: Int,
    val bio: String?,
    val joinedAt: Instant?,
    val posts: Int,
    val comments: Int,
    val follows: Int,
    val fans: Int,
    val roles: List<Role>,
    val followed: Boolean,
    val readme: String?,
)

/** 名单里的一个人：找人、关注和粉丝列表只给这些，没有身份和个人说明，要看全的得取 [Member] */
data class MemberSummary(val uid: Long, val name: String?, val level: Int, val posts: Int, val comments: Int)

/** 用户主页列表里的一个帖子，主题帖和收藏都是它。站点只给标题和阅读权限，不给时间和摘要 */
data class MemberPost(val postId: Long, val title: String, val readLimit: ReadLimit?)

/** 用户主页列表里的一条评论，floor 是 0 时就是主楼。text 是站点给的评论文字，没有文字时为空 */
data class MemberComment(val postId: Long, val title: String, val readLimit: ReadLimit?, val floor: Int, val text: String)

/** 用户接口的解析：用户信息、主页上的列表、按名字找人、关注和粉丝 */
internal object Members {
    private const val DETAIL = "detail"
    private const val MEMBERS = "memberList"
    private const val DISCUSSIONS = "discussions"
    private const val COMMENTS = "comments"

    /** 网页把这些文字放进普通的 HTML 元素，连续的空白显示成一个空格，首尾的空白不显示 */
    private val WHITESPACE = Regex("\\s+")
    private val AVATAR_URL = Regex("^${Regex.escape(NodeSeek.BASE_URL)}/avatar/\\d+\\.png$")
    private val SPACE_PATH = Regex("^/space/(\\d+)(?:[#?].*)?$")

    /** 我关注的人和关注我的人，站点只给登录的账号自己看，一次给出全部，没有分页 */
    val FOLLOWING_URL = siteApi("/api/fans/follow")
    val FOLLOWERS_URL = siteApi("/api/fans/fans")

    /** 用户信息，带上个人说明页 */
    fun infoUrl(uid: Long) = siteApi("/api/account/getInfo/$uid?readme=1")

    /** 只看等级时的用户信息，不带个人说明页，比 [infoUrl] 轻 */
    fun levelUrl(uid: Long) = siteApi("/api/account/getInfo/$uid")

    /** 网页上 @名字 链到的地址：有这个名字（大小写一致）的用户时站点跳到他的主页，没有时返回 404 */
    fun byNameUrl(name: String) = sitePage("/member?t=${encodePath(name)}")

    /** 用户的主题帖，一页一页往后取，取到空的一页就是没有了。评论也一样 */
    fun postsUrl(uid: Long, page: Int) = siteApi("/api/content/list-discussions?uid=$uid&page=$page")

    fun commentsUrl(uid: Long, page: Int) = siteApi("/api/content/list-comments?uid=$uid&page=$page")

    /** 按名字找人，名字里包含这段文字就算，不分大小写。要登录，和搜帖子共用 [NodeSeek.SEARCH_INTERVAL_MS] 的限速 */
    fun findUrl(name: String) = siteApi("/api/account/find/${encodePath(name)}")

    /** 用户主页的网页地址 */
    fun spaceUrl(uid: Long) = sitePage("/space/$uid")

    fun avatarUrl(uid: Long) = "${NodeSeek.BASE_URL}/avatar/$uid.png"

    /** 是不是用户头像的地址 */
    fun isAvatarUrl(url: String): Boolean = AVATAR_URL.matches(url)

    /** 用户主页地址（/space/uid）里的 uid，别的地址返回 null */
    fun spaceLink(url: String): Long? = SiteLinks.path(url)?.let(SPACE_PATH::matchEntire)?.groupValues?.get(1)?.toLongOrNull()

    /** 关注或取消关注一个用户 */
    fun followRequest(uid: Long, followed: Boolean) = SiteRequest(
        path = if (followed) "/api/fans/add" else "/api/fans/del",
        body = Requests.json { put("followed_member_id", uid) },
    )

    fun member(text: String): Member =
        (Responses.accepted(text)[DETAIL] as? JsonObject)?.let(::member) ?: throw UnreadableReply()

    /** 用户信息里的等级 */
    fun level(text: String): Int = (Responses.accepted(text)[DETAIL] as? JsonObject)?.int("rank") ?: throw UnreadableReply()

    /** 一串用户：按名字找人的结果、我关注的人、关注我的人，都是这个格式 */
    fun list(text: String): List<MemberSummary> = Responses.accepted(text).items(MEMBERS).mapNotNull(::summary).distinctBy { it.uid }

    fun posts(text: String, page: Int): Page<MemberPost, Int> = openEndedPage(Responses.accepted(text).items(DISCUSSIONS).mapNotNull(::post), page)

    fun comments(text: String, page: Int): Page<MemberComment, Int> = openEndedPage(
        Responses.accepted(text).items(COMMENTS).mapNotNull { json ->
            MemberComment(
                postId = json.long("post_id") ?: return@mapNotNull null,
                title = json.shown("title"),
                readLimit = readLimit(json),
                floor = json.int("floor_id") ?: return@mapNotNull null,
                text = json.shown("text"),
            )
        },
        page,
    )

    private fun member(json: JsonObject): Member? = Member(
        uid = json.long("member_id") ?: return null,
        name = json.str("member_name"),
        level = json.int("rank") ?: 0,
        coin = json.int("coin") ?: 0,
        stardust = json.int("stardust") ?: 0,
        bio = json.shown("bio").takeIf { it.isNotEmpty() },
        joinedAt = json.time("created_at"),
        posts = json.int("nPost") ?: 0,
        comments = json.int("nComment") ?: 0,
        follows = json.int("follows") ?: 0,
        fans = json.int("fans") ?: 0,
        roles = parseRoles(json.items("roles")),
        followed = json.bool("followed") ?: false,
        readme = json.str("readme")?.takeIf { it.isNotBlank() },
    )

    private fun summary(json: JsonObject): MemberSummary? = MemberSummary(
        uid = json.long("member_id") ?: return null,
        name = json.str("member_name"),
        level = json.int("rank") ?: 0,
        posts = json.int("nPost") ?: 0,
        comments = json.int("nComment") ?: 0,
    )

    fun post(json: JsonObject): MemberPost? =
        MemberPost(json.long("post_id") ?: return null, json.shown("title"), readLimit(json))

    private fun readLimit(json: JsonObject): ReadLimit? = json.int("rank")?.let(ReadLimit::of)

    /** 按网页显示出来的样子取文字 */
    private fun JsonObject.shown(key: String): String = str(key).orEmpty().trim().replace(WHITESPACE, " ")

    private fun encodePath(text: String) = URLEncoder.encode(text, "UTF-8").replace("+", "%20")
}
