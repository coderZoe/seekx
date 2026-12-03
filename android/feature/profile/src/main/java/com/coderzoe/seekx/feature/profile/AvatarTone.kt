package com.coderzoe.seekx.feature.profile

import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import coil3.SingletonImageLoader
import coil3.compose.LocalPlatformContext
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import com.coderzoe.seekx.ui.rememberAvatarRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** 取色时把头像缩到这么大，够看出主色 */
private const val SAMPLE_SIZE = 32
private const val HUE_GROUPS = 12
private const val GROUP_DEGREES = 360f / HUE_GROUPS

/** 饱和度和亮度低于这些的像素算没有颜色，不参与取色 */
private const val MIN_SATURATION = 0.2f
private const val MIN_VALUE = 0.15f

/** 有颜色的像素不到这个比例时，当作头像没有颜色 */
private const val MIN_COLORED_SHARE = 0.05f

/** 头像的主色，还没取到或头像几乎没有颜色时为 null */
@Composable
internal fun rememberAvatarTone(uid: Long): Color? {
    val context = LocalPlatformContext.current
    var tone by remember(uid) { mutableStateOf<Color?>(null) }
    val request = rememberAvatarRequest(uid) {
        size(SAMPLE_SIZE)
        allowHardware(false)
    }
    LaunchedEffect(request) {
        val image = (SingletonImageLoader.get(context).execute(request) as? SuccessResult)?.image ?: return@LaunchedEffect
        tone = withContext(Dispatchers.Default) { dominantTone(image.toBitmap()) }
    }
    return tone
}

/** 按色相把有颜色的像素分成 [HUE_GROUPS] 组，每个像素按饱和度乘亮度计分，取得分最高那组的平均色相和饱和度 */
private fun dominantTone(bitmap: Bitmap): Color? {
    val pixels = IntArray(bitmap.width * bitmap.height)
    bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
    val weight = FloatArray(HUE_GROUPS)
    val hueSum = FloatArray(HUE_GROUPS)
    val saturationSum = FloatArray(HUE_GROUPS)
    val hsv = FloatArray(3)
    var colored = 0
    for (pixel in pixels) {
        if (android.graphics.Color.alpha(pixel) < 128) continue
        android.graphics.Color.colorToHSV(pixel, hsv)
        if (hsv[1] < MIN_SATURATION || hsv[2] < MIN_VALUE) continue
        val group = (hsv[0] / GROUP_DEGREES).toInt().coerceIn(0, HUE_GROUPS - 1)
        val score = hsv[1] * hsv[2]
        weight[group] += score
        hueSum[group] += hsv[0] * score
        saturationSum[group] += hsv[1] * score
        colored++
    }
    if (colored < pixels.size * MIN_COLORED_SHARE) return null
    val best = weight.indices.maxBy { weight[it] }
    return Color.hsv(hueSum[best] / weight[best], saturationSum[best] / weight[best], 1f)
}
