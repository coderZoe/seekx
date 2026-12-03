package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Inline

/** 签名最多显示几行，多出来的裁掉，和网页一样不让签名喧宾夺主 */
private const val SIGNATURE_LINES = 2

private val SIGNATURE_DASH = 3.dp

/** 楼层正文下面的签名，照网页：上面一道通栏虚线，淡色小字，最多 [SIGNATURE_LINES] 行、多出来的直接裁掉，链接能点，能长按选字 */
@Composable
fun Signature(signature: List<Inline>, context: ContentContext, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    val line = scheme.hairline
    RichText(
        inlines = signature,
        style = MaterialTheme.typography.signature.copy(color = scheme.signatureText),
        context = context,
        maxLines = SIGNATURE_LINES,
        linkColor = scheme.signatureLink,
        overflow = TextOverflow.Clip,
        selectable = true,
        modifier = modifier
            .padding(top = 10.dp)
            .fillMaxWidth()
            .drawBehind {
                val stroke = 1.dp.toPx()
                val dash = SIGNATURE_DASH.toPx()
                drawLine(line, Offset(0f, stroke / 2), Offset(size.width, stroke / 2), stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash)))
            }
            .padding(top = 4.dp),
    )
}
