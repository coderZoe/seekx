package com.coderzoe.seekx.core

/** 等级进度：现在是 level 级、有 coin 个鸡腿；经验条从 start 级到 next 级，要从 from 个鸡腿攒到 to 个 */
data class LevelProgress(val level: Int, val start: Int, val next: Int, val from: Int, val to: Int, val coin: Int) {
    /** 进度条走了多少，从 0 到 1 */
    val fraction: Float get() = ((coin - from).toFloat() / (to - from)).coerceIn(0f, 1f)

    /** 升到 next 级还差多少鸡腿。已经是 next 级或更高、或者鸡腿已经够了时为 null */
    val toNext: Int? get() = (to - coin).takeIf { it > 0 && level < next }
}

/** 等级进度的规则，和网页的进度页一致：等级最多按 5 算，一级从 级数²×100 个鸡腿开始，到下一级的 (级数+1)²×100 为止 */
internal object Levels {
    private const val CAP = 5
    private const val STEP = 100

    fun progress(level: Int, coin: Int): LevelProgress {
        val start = minOf(level, CAP)
        return LevelProgress(level, start, start + 1, threshold(start), threshold(start + 1), coin)
    }

    private fun threshold(level: Int) = level * level * STEP
}
