package com.coderzoe.seekx.core

import java.time.Instant

enum class Sort(internal val param: String) {
    ReplyTime("replyTime"),
    PostTime("postTime"),
}

/**
 * 站点的分区，照页面配置里的分区列表：adminOnly 是只有管理员能发帖；inHome 是配置里在不在首页"全部"里显示，
 * 能自己选的分区（customizable）这一项是它的默认
 */
data class Category(val key: String, val name: String, val adminOnly: Boolean, val inHome: Boolean, val customizable: Boolean)

/** 自定义首页版块里的一项：分区和现在在首页"全部"里显不显示 */
data class HomeSection(val category: Category, val shown: Boolean)

/** 网页做某件事之前弹出的确认：标题、说明、取消和确定按钮上的字 */
data class Confirmation(val title: String, val message: String, val cancel: String, val confirm: String)

/** 登录的账号：uid、名字（站点没给时为 null）和等级；admin 是站点管理员，网页只对管理员放开只读帖子里的回复和编辑 */
data class CurrentUser(val uid: Long, val name: String?, val level: Int, val admin: Boolean)

/** 我的鸡腿和星辰 */
data class Balance(val coin: Int, val stardust: Int) {
    /** 这种付法对应的余额 */
    operator fun get(payment: InvitePayment): Int = when (payment) {
        InvitePayment.Coin -> coin
        InvitePayment.Stardust -> stardust
    }

    /** 这种付法的余额换成 amount */
    fun with(payment: InvitePayment, amount: Int): Balance = when (payment) {
        InvitePayment.Coin -> copy(coin = amount)
        InvitePayment.Stardust -> copy(stardust = amount)
    }
}

/** 站点页面里的登录信息：登录的是谁，和这个账号现在的余额、收藏的帖子数、没看过的私信和通知数 */
data class MyAccount(val user: CurrentUser, val balance: Balance, val collections: Int, val unread: UnreadCounts)

data class PageInfo(val account: MyAccount?, val categories: List<Category>)

/** 列表里的一个帖子。award 是精品（网页上的"推荐阅读"），locked 是只读、不能回复，readLimit 是要多少级才能看 */
data class PostSummary(
    val id: Long,
    val title: String,
    val authorName: String?,
    val authorUid: Long?,
    val views: Int?,
    val comments: Int?,
    val lastActive: Instant?,
    val categoryName: String?,
    val pinned: Boolean,
    val award: Boolean,
    val locked: Boolean,
    val readLimit: ReadLimit?,
)

/** 帖子的阅读权限，所有人都能看的帖子没有这一项 */
sealed interface ReadLimit {
    /** 要求的最低等级 */
    data class Level(val level: Int) : ReadLimit

    /** 只有作者自己能看 */
    data object Private : ReadLimit

    companion object {
        private const val PUBLIC_RANK = 0
        private const val PRIVATE_RANK = 255

        /** 站点的阅读等级数：0 是所有人能看（没有限制，为 null），255 是只有作者能看，其余是要求的最低等级 */
        @SiteAccess
        fun of(rank: Int): ReadLimit? = when (rank) {
            PUBLIC_RANK -> null
            PRIVATE_RANK -> Private
            else -> Level(rank)
        }

        /** 帖子要求的阅读等级比 level 高，只有作者能看的按 255 算 */
        internal fun above(limit: ReadLimit?, level: Int): Boolean = rankOf(limit) > level

        /** 换回站点的阅读等级数，[of] 反过来 */
        @SiteAccess
        fun rankOf(limit: ReadLimit?): Int = when (limit) {
            null -> PUBLIC_RANK
            Private -> PRIVATE_RANK
            is Level -> limit.level
        }
    }
}

/** 帖子列表的一页。rotating 是网页最上面轮流显示的那几个置顶帖，只在首页和分区的第一页有 */
data class PostListPage(override val items: List<PostSummary>, override val next: Int?, val rotating: List<PostSummary>) : Page<PostSummary, Int>

/** 站点上的一个人：uid 和名字，站点没给的为 null */
data class SiteUser(val uid: Long?, val name: String?)

/** 帖子的一页。op 是楼主，每一页的页面配置里都有，不只第 1 页 */
data class PostPage(
    val id: Long,
    val title: String,
    val op: SiteUser?,
    /** 分区的代号 */
    val category: String?,
    val categoryName: String?,
    val views: Int?,
    val page: Int,
    val pageCount: Int,
    val collectionCount: Int,
    val collected: Boolean,
    val award: Boolean,
    val locked: Boolean,
    val readLimit: ReadLimit?,
    val comments: List<Comment>,
)

/** 一层楼的作者：isOp 表示是楼主，roles 是站点给的身份称号 */
data class Author(
    val user: SiteUser,
    val isOp: Boolean,
    val roles: List<Role>,
)

data class Comment(
    val id: Long,
    val floor: Int,
    val hot: Boolean,
    val pinned: Boolean,
    val author: Author,
    val createdAt: Instant?,
    val editedAt: Instant?,
    val markdown: String,
    val upvoted: Boolean,
    val liked: Boolean,
    val disliked: Boolean,
    val upvoteCount: Int,
    val likeCount: Int,
    val dislikeCount: Int,
    val body: CommentBody,
    /** 签名：作者在网站设置里填的，站点渲染好随楼层一起给，段落之间换行；只有登录后的页面才有，没有时为空 */
    val signature: List<Inline>,
)
