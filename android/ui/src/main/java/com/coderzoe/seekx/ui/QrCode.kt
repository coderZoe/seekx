package com.coderzoe.seekx.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import com.google.zxing.qrcode.encoder.Encoder

/** 二维码四周的白边，扫码要靠它认出码的边界 */
private val QUIET_ZONE = 10.dp
private val QR_SHAPE = RoundedCornerShape(12.dp)

/** 扫码的软件按白底黑块认，深色模式下也不换 */

/** 把 text 编成二维码画出来，size 是含白边的边长；黑块拼成一条路径一起画 */
@Composable
fun QrCode(text: String, size: Dp, modifier: Modifier = Modifier) {
    val matrix = remember(text) {
        Encoder.encode(text, ErrorCorrectionLevel.M, mapOf(EncodeHintType.CHARACTER_SET to Charsets.UTF_8.name())).matrix
    }
    val scheme = MaterialTheme.colorScheme
    Canvas(modifier.size(size).clip(QR_SHAPE).background(scheme.qrBackground).padding(QUIET_ZONE)) {
        val cell = this.size.width / matrix.width
        val dark = Path()
        for (y in 0 until matrix.height) {
            for (x in 0 until matrix.width) {
                if (matrix.get(x, y).toInt() == 1) dark.addRect(Rect(Offset(x * cell, y * cell), Size(cell, cell)))
            }
        }
        drawPath(dark, scheme.qrModule)
    }
}
