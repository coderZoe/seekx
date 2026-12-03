package com.coderzoe.seekx.editor

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.data.AvatarCrop
import com.coderzoe.seekx.data.AvatarSource
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.ViewerDialog
import com.coderzoe.seekx.ui.contentOnDark
import com.coderzoe.seekx.ui.cropShade
import kotlin.math.min
import kotlin.math.roundToInt

/** 裁剪框离屏幕边、离下面那一栏多远 */
private val FRAME_MARGIN = 24.dp

/** 框里那个圆的线宽，圆里是头像显示出来的样子 */
private val RING_WIDTH = 1.5.dp

/** 下面取消、完成那一栏的高度 */
private val BAR_HEIGHT = 56.dp

/** 裁头像：黑底上一个方框，框外压暗，单指拖动、双指缩放选范围，规则照网页；uploading 时"完成"在转圈，uploaded 后自己收起，收起后调 onClosed */
@Composable
internal fun AvatarCropper(source: AvatarSource, uploading: Boolean, uploaded: Boolean, toasts: ToastState, onClosed: () -> Unit, onDone: (AvatarCrop) -> Unit) {
    val image = remember(source) { source.bitmap.asImageBitmap() }
    val density = LocalDensity.current
    val scheme = MaterialTheme.colorScheme
    ViewerDialog(onClosed) { close ->
        LaunchedEffect(uploaded) { if (uploaded) close() }
        BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            val margin = with(density) { FRAME_MARGIN.toPx() }
            val area = Size(constraints.maxWidth.toFloat(), constraints.maxHeight - with(density) { BAR_HEIGHT.toPx() })
            val side = min(area.width, area.height) - margin * 2
            val window = Rect(Offset((area.width - side) / 2, (area.height - side) / 2), Size(side, side))
            val frame = remember(source, side) { CropFrame(source.bitmap.width.toFloat(), source.bitmap.height.toFloat(), source.minSide, side) }
            val shade = scheme.cropShade
            val ring = scheme.contentOnDark
            Canvas(
                Modifier.fillMaxSize().pointerInput(frame, window) {
                    detectTransformGestures { centroid, pan, zoom, _ -> frame.move(centroid - window.topLeft, pan, zoom) }
                },
            ) {
                drawImage(
                    image = image,
                    dstOffset = IntOffset((window.left + frame.x).roundToInt(), (window.top + frame.y).roundToInt()),
                    dstSize = IntSize((frame.width * frame.scale).roundToInt(), (frame.height * frame.scale).roundToInt()),
                    filterQuality = FilterQuality.High,
                )
                val outside = Path().apply {
                    fillType = PathFillType.EvenOdd
                    addRect(Rect(Offset.Zero, size))
                    addRect(window)
                }
                drawPath(outside, shade)
                drawCircle(ring, radius = side / 2, center = window.center, style = Stroke(RING_WIDTH.toPx()))
            }
            Row(
                Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(BAR_HEIGHT).padding(horizontal = 8.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PlainTextButton("取消", close, color = scheme.contentOnDark)
                Text("拖动、缩放选好范围", style = MaterialTheme.typography.bodySmall, color = scheme.contentOnDark)
                PlainTextButton("完成", { onDone(frame.crop()) }, color = scheme.contentOnDark, busy = uploading)
            }
            ToastHost(toasts, Modifier.align(Alignment.BottomCenter).padding(bottom = BAR_HEIGHT))
        }
    }
}

/** 方框里图的位置和大小：width、height 是图的像素，minSide 是框最小能框住图上多大一块，side 是方框在屏幕上的边长；scale 是图每个像素在屏幕上多大，x、y 是图的左上角离方框左上角多远 */
@Stable
private class CropFrame(val width: Float, val height: Float, private val minSide: Float, private val side: Float) {
    private val minScale = side / min(width, height)
    private val maxScale = maxOf(minScale, side / minSide)

    var scale by mutableFloatStateOf(minScale)
        private set

    /** 一开始图正好盖满方框、居中 */
    var x by mutableFloatStateOf((side - width * minScale) / 2)
        private set
    var y by mutableFloatStateOf((side - height * minScale) / 2)
        private set

    /** 跟着手指挪动、缩放：缩放以双指中间为中心，centroid 是相对方框左上角的位置 */
    fun move(centroid: Offset, pan: Offset, zoom: Float) {
        val next = (scale * zoom).coerceIn(minScale, maxScale)
        val ratio = next / scale
        x = (centroid.x - (centroid.x - x) * ratio + pan.x).coerceIn(-overhang(width * next), 0f)
        y = (centroid.y - (centroid.y - y) * ratio + pan.y).coerceIn(-overhang(height * next), 0f)
        scale = next
    }

    /** 图在这个方向上比方框长出多少，也就是最多能往回挪多少。图总是盖满方框，不会是负的；正好一样长时按小数算可能差一点点，按 0 算 */
    private fun overhang(extent: Float) = maxOf(extent - side, 0f)

    /** 框住的是图上哪一块 */
    fun crop() = AvatarCrop(left = -x / scale, top = -y / scale, side = side / scale)
}
