package com.coderzoe.seekx.data

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

private const val PREFERENCES = "settings"
private const val APPEARANCE_KEY = "appearance"
private const val MARK_VISITED_KEY = "mark_visited"
private const val OFFER_DRAFTS_KEY = "offer_drafts"
private const val SHOW_LEVELS_KEY = "show_levels"
private const val SHOW_SIGNATURES_KEY = "show_signatures"
private const val HIDE_HIGH_LEVEL_POSTS_KEY = "hide_high_level_posts"
private const val HIDE_PINNED_POSTS_KEY = "hide_pinned_posts"
private const val BLOCKED_REPLIES_KEY = "blocked_replies"
private const val MUTED_KINDS_KEY = "muted_kinds"
private const val NOTIFICATION_TIP_CLOSED_KEY = "notification_tip_closed"
private const val NOTIFICATION_ASKED_KEY = "notification_asked"

/** 外观：跟着手机的深浅色，或者一直浅色、一直深色 */
enum class Appearance { System, Light, Dark }

/** 帖子里屏蔽的人的回复怎么显示：不显示（和网页一样），或者折成一行、点开能看 */
enum class BlockedReplies { Hidden, Folded }

/** 这台手机上 app 自己的设置，和登录哪个账号无关，存在本机 */
class Settings internal constructor(context: Context) {
    private val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    private val appearanceState = MutableStateFlow(readAppearance())
    private val markVisitedState = MutableStateFlow(preferences.getBoolean(MARK_VISITED_KEY, true))
    private val offerDraftsState = MutableStateFlow(preferences.getBoolean(OFFER_DRAFTS_KEY, true))
    private val showLevelsState = MutableStateFlow(preferences.getBoolean(SHOW_LEVELS_KEY, false))
    private val showSignaturesState = MutableStateFlow(preferences.getBoolean(SHOW_SIGNATURES_KEY, false))
    private val hideHighLevelPostsState = MutableStateFlow(preferences.getBoolean(HIDE_HIGH_LEVEL_POSTS_KEY, true))
    private val hidePinnedPostsState = MutableStateFlow(preferences.getBoolean(HIDE_PINNED_POSTS_KEY, false))
    private val blockedRepliesState = MutableStateFlow(readBlockedReplies())
    private val mutedKindsState = MutableStateFlow(readMutedKinds())
    private val notificationTipClosedState = MutableStateFlow(preferences.getBoolean(NOTIFICATION_TIP_CLOSED_KEY, false))

    val appearance: StateFlow<Appearance> = appearanceState

    /** 帖子列表里看过的帖子标题换一种颜色，默认打开 */
    val markVisited: StateFlow<Boolean> = markVisitedState

    /** 打开发帖、回复、编辑时接着上次没发出去的草稿写，默认打开；关掉时草稿照样存、旧的也不删，只是不拿出来 */
    val offerDrafts: StateFlow<Boolean> = offerDraftsState

    /** 帖子里楼层作者名字旁显示等级，默认关；关着时也不去查等级 */
    val showLevels: StateFlow<Boolean> = showLevelsState

    /** 帖子里楼层下面显示作者的签名，默认关 */
    val showSignatures: StateFlow<Boolean> = showSignaturesState

    /** 首页和推荐阅读的列表里不显示阅读等级比我高的帖子，规则见 [com.coderzoe.seekx.core.NodeSeek.aboveLevel]；默认开，和 NodeSeek X 一样 */
    val hideHighLevelPosts: StateFlow<Boolean> = hideHighLevelPostsState

    /** 首页列表里不显示置顶帖，连同最上面的轮播一起；默认关 */
    val hidePinnedPosts: StateFlow<Boolean> = hidePinnedPostsState

    /** 帖子里屏蔽的人的回复怎么显示，默认不显示 */
    val blockedReplies: StateFlow<BlockedReplies> = blockedRepliesState

    /** 不发系统通知的那几种消息，默认每种都发 */
    val mutedKinds: StateFlow<Set<InboxKind>> = mutedKindsState

    /** 消息页顶上"打开通知"的提示被关掉了，以后不再出现 */
    val notificationTipClosed: StateFlow<Boolean> = notificationTipClosedState

    /** 弹过系统问要不要允许通知的框（安卓 13 起）。问过、系统又说不用再解释时，就是被拒绝到不再弹框了，只能去系统设置里开 */
    val notificationAsked: Boolean get() = preferences.getBoolean(NOTIFICATION_ASKED_KEY, false)

    fun setAppearance(value: Appearance) {
        preferences.edit().putString(APPEARANCE_KEY, value.stored).apply()
        appearanceState.value = value
    }

    fun setMarkVisited(value: Boolean) {
        preferences.edit().putBoolean(MARK_VISITED_KEY, value).apply()
        markVisitedState.value = value
    }

    fun setShowLevels(value: Boolean) {
        preferences.edit().putBoolean(SHOW_LEVELS_KEY, value).apply()
        showLevelsState.value = value
    }

    fun setShowSignatures(value: Boolean) {
        preferences.edit().putBoolean(SHOW_SIGNATURES_KEY, value).apply()
        showSignaturesState.value = value
    }

    fun setHideHighLevelPosts(value: Boolean) {
        preferences.edit().putBoolean(HIDE_HIGH_LEVEL_POSTS_KEY, value).apply()
        hideHighLevelPostsState.value = value
    }

    fun setHidePinnedPosts(value: Boolean) {
        preferences.edit().putBoolean(HIDE_PINNED_POSTS_KEY, value).apply()
        hidePinnedPostsState.value = value
    }

    fun setBlockedReplies(value: BlockedReplies) {
        preferences.edit().putString(BLOCKED_REPLIES_KEY, value.stored).apply()
        blockedRepliesState.value = value
    }

    /** 这种消息发不发系统通知 */
    fun setNotified(kind: InboxKind, notified: Boolean) {
        val muted = if (notified) mutedKindsState.value - kind else mutedKindsState.value + kind
        preferences.edit().putStringSet(MUTED_KINDS_KEY, muted.mapTo(HashSet()) { it.stored }).apply()
        mutedKindsState.value = muted
    }

    fun closeNotificationTip() {
        preferences.edit().putBoolean(NOTIFICATION_TIP_CLOSED_KEY, true).apply()
        notificationTipClosedState.value = true
    }

    fun markNotificationAsked() {
        preferences.edit().putBoolean(NOTIFICATION_ASKED_KEY, true).apply()
    }

    fun setOfferDrafts(value: Boolean) {
        preferences.edit().putBoolean(OFFER_DRAFTS_KEY, value).apply()
        offerDraftsState.value = value
    }

    private fun readAppearance(): Appearance {
        val stored = preferences.getString(APPEARANCE_KEY, null)
        return Appearance.entries.firstOrNull { it.stored == stored } ?: Appearance.System
    }

    private fun readBlockedReplies(): BlockedReplies {
        val stored = preferences.getString(BLOCKED_REPLIES_KEY, null)
        return BlockedReplies.entries.firstOrNull { it.stored == stored } ?: BlockedReplies.Hidden
    }

    private fun readMutedKinds(): Set<InboxKind> {
        val stored = preferences.getStringSet(MUTED_KINDS_KEY, null).orEmpty()
        return InboxKind.entries.filterTo(HashSet()) { it.stored in stored }
    }
}

/** 下面三个是选项存在本机的值：写死，不跟着选项在代码里的名字变 */
private val Appearance.stored: String
    get() = when (this) {
        Appearance.System -> "System"
        Appearance.Light -> "Light"
        Appearance.Dark -> "Dark"
    }

private val BlockedReplies.stored: String
    get() = when (this) {
        BlockedReplies.Hidden -> "Hidden"
        BlockedReplies.Folded -> "Folded"
    }

private val InboxKind.stored: String
    get() = when (this) {
        InboxKind.Comments -> "Comments"
        InboxKind.Chats -> "Chats"
        InboxKind.Reactions -> "Reactions"
        InboxKind.Following -> "Following"
        InboxKind.System -> "System"
    }
