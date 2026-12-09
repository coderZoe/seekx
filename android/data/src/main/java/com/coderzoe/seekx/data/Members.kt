package com.coderzoe.seekx.data

import com.coderzoe.seekx.core.Balance
import com.coderzoe.seekx.core.Member
import com.coderzoe.seekx.core.MemberComment
import com.coderzoe.seekx.core.MemberPost
import com.coderzoe.seekx.core.MemberSummary
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.core.Page
import com.coderzoe.seekx.core.SiteLink
import kotlinx.coroutines.withContext

/** 用户：主页上的信息和列表、关注、按名字找人、我的关注和粉丝 */
class Members internal constructor(
    private val site: SiteClient,
    private val sessionStore: SessionStore,
    private val wallet: Wallet,
    private val levels: MemberLevels,
    private val searches: SearchPacing,
    private val images: SiteImages,
) {
    /** 向站点核对这个人的头像，换了就存下新的，各处正在显示的跟着换；进他的主页时在后台做 */
    suspend fun refreshAvatar(uid: Long) = withContext(SiteWork.prefetch("头像")) { images.refresh(NodeSeek.avatarUrl(uid)) }

    /** 一个人的完整信息，顺手记下他的等级。是自己时，登录状态里的等级和钱包里的余额跟着更新 */
    suspend fun load(uid: Long): Member {
        val owner = sessionStore.identity
        val member = site.read(NodeSeek.memberUrl(uid), parse = NodeSeek::parseMember)
        levels.record(member.uid, member.level)
        if (owner.uid == member.uid) {
            sessionStore.refresh(member.uid) { it.copy(name = member.name, level = member.level) }
            wallet.update(owner, Balance(member.coin, member.stardust))
        }
        return member
    }

    /** 按完整的名字找 uid，和网页点 @名字 一样，名字要一字不差。没有这个用户时返回 null */
    suspend fun uidOf(name: String): Long? = site.redirectTarget(NodeSeek.memberByNameUrl(name))?.let { (NodeSeek.siteLink(it) as? SiteLink.Member)?.uid }

    /** uid 的主题帖的一页，page 是上一页给的 next，第一页不传 */
    suspend fun posts(uid: Long, page: Int? = null): Page<MemberPost, Int> {
        val number = page ?: NodeSeek.FIRST_PAGE
        return site.read(NodeSeek.memberPostsUrl(uid, number)) { NodeSeek.parseMemberPosts(it, number) }
    }

    /** uid 的评论的一页，page 是上一页给的 next，第一页不传 */
    suspend fun comments(uid: Long, page: Int? = null): Page<MemberComment, Int> {
        val number = page ?: NodeSeek.FIRST_PAGE
        return site.read(NodeSeek.memberCommentsUrl(uid, number)) { NodeSeek.parseMemberComments(it, number) }
    }

    /** 关注或取消关注，站点拒绝时抛出 SiteRefusal */
    suspend fun setFollowed(uid: Long, followed: Boolean) {
        sessionStore.requireUser("登录后才能关注")
        NodeSeek.checkAccepted(site.post(NodeSeek.followRequest(uid, followed)))
    }

    /** 按名字找人，和搜帖子共用站点的搜索限速（[SearchPacing]），离上次搜索太近时先等够；站点还是嫌太快时抛出带站点原话的 SiteRefusal */
    suspend fun find(name: String): List<MemberSummary> {
        sessionStore.requireUser("登录后才能找人")
        return searches.search { site.read(NodeSeek.findMembersUrl(name), parse = NodeSeek::parseMemberList) }
    }

    /** 我关注的人，一次取全部 */
    suspend fun following(): List<MemberSummary> {
        sessionStore.requireUser("登录后才能看关注")
        return site.read(NodeSeek.FOLLOWING_URL, parse = NodeSeek::parseMemberList)
    }

    /** 关注我的人，一次取全部 */
    suspend fun followers(): List<MemberSummary> {
        sessionStore.requireUser("登录后才能看粉丝")
        return site.read(NodeSeek.FOLLOWERS_URL, parse = NodeSeek::parseMemberList)
    }
}
