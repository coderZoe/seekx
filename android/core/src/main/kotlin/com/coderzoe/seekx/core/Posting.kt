package com.coderzoe.seekx.core

/** 发帖页下面的"重要提醒"：标题、几条规则和最后一句 */
data class PostingNotice(val title: String, val rules: List<String>, val closing: String)

/** 发新帖和编辑主楼的规则，照网页发帖页和帖子页共用的编辑器：检查和确认的原话、阅读限制的选项、"重要提醒" */
internal object Posting {
    private const val TITLE_MISSING = "标题不能为空"
    private const val CATEGORY_MISSING = "请选择正确的板块"
    private const val INSIDE = "inside"
    private const val INSIDE_FEE = "发内板需要收取5鸡腿手续费，是否继续？"
    private const val PRIVATE_FEE = "公开帖子设为私有需要收取10鸡腿手续费，是否继续？"
    private const val PUBLIC_TEXT = "公开"
    private const val PRIVATE_TEXT = "私有"

    val NOTICE = PostingNotice(
        title = "重要提醒",
        rules = listOf(
            "敏感话题请发“内版”，可在板块选项中找到",
            "推广自己的发卡站，或者涉及大量出售，必须发在推广版块",
            "提倡理性讨论，禁止人身攻击",
        ),
        closing = "不遵守以上规则会被惩罚或者封号",
    )

    val PAGE = sitePage("/new-discussion")

    /** 照网页点发布时的顺序检查：先标题（去掉首尾空白后不能是空的），再板块；正文网页不查 */
    fun problem(title: String, category: Category?): String? = when {
        title.isBlank() -> TITLE_MISSING
        category == null -> CATEGORY_MISSING
        else -> null
    }

    /** 编辑主楼时网页只查标题；板块编辑时改不了 */
    fun editProblem(title: String): String? = TITLE_MISSING.takeIf { title.isBlank() }

    /** 发到这个板块要先确认的扣费说明，不用确认时为 null */
    fun fee(category: Category): String? = INSIDE_FEE.takeIf { category.key == INSIDE }

    /** 编辑主楼时阅读限制从 before 改成 after 要先确认的扣费说明：原来不是私有、改成私有时要，否则为 null */
    fun editFee(before: ReadLimit?, after: ReadLimit?): String? = PRIVATE_FEE.takeIf { after == ReadLimit.Private && before != ReadLimit.Private }

    /** 发帖能选的板块：站点给的分区去掉只有管理员能用的 */
    fun categories(all: List<Category>): List<Category> = all.filterNot { it.adminOnly }

    /** 阅读限制的选项：公开、Lv1 到自己的等级、私有，网页的默认是公开 */
    fun readLimits(myLevel: Int): List<ReadLimit?> = listOf(null) + (1..myLevel).map(ReadLimit::Level) + ReadLimit.Private

    /** 阅读限制在网页下拉框里的写法 */
    fun readLimitText(limit: ReadLimit?): String = when (limit) {
        null -> PUBLIC_TEXT
        ReadLimit.Private -> PRIVATE_TEXT
        is ReadLimit.Level -> "Lv${limit.level}"
    }
}
