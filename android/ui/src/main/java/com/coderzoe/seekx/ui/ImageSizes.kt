package com.coderzoe.seekx.ui

import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.unit.IntSize

/** 一页里图片和表情的原始尺寸：加载过一次就记住，滑回来时先按它占好位置；页面建一份，由正文组件记，只放在内存里 */
@Stable
class ImageSizes {
    private val sizes = mutableStateMapOf<String, IntSize>()

    operator fun get(url: String): IntSize? = sizes[url]

    internal fun record(url: String, size: IntSize) {
        sizes[url] = size
    }
}
