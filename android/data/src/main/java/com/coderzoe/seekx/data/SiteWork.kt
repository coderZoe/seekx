package com.coderzoe.seekx.data

import kotlinx.coroutines.currentCoroutineContext
import kotlin.coroutines.AbstractCoroutineContextElement
import kotlin.coroutines.CoroutineContext

/** 站点请求是为什么事发的，放进协程上下文，里面一路调用到的请求都照它：名额紧张时按 [kind] 排先后，同一类里按 [name] 轮流；没标明的请求算用户在等的 */
class SiteWork private constructor(internal val kind: Kind, internal val name: String) : AbstractCoroutineContextElement(SiteWork) {
    /** 按先后排：用户在等的最先，定时查的最后 */
    internal enum class Kind { Interactive, Prefetch, Poll }

    companion object Key : CoroutineContext.Key<SiteWork> {
        /** 用户还没在等、提前取好的 */
        fun prefetch(name: String) = SiteWork(Kind.Prefetch, name)

        /** 每隔一会儿查一次的，要写成查完再等的循环 */
        fun poll(name: String) = SiteWork(Kind.Poll, name)

        internal val Interactive = SiteWork(Kind.Interactive, "用户在等的")

        /** 用户在等、一下子会有一批的，单独算一件事，和别的用户在等的轮流 */
        internal fun interactive(name: String) = SiteWork(Kind.Interactive, name)

        /** 现在这段工作是为什么事，没标明时算用户在等的 */
        internal suspend fun current(): SiteWork = currentCoroutineContext()[SiteWork] ?: Interactive
    }
}
