package com.coderzoe.seekx.feature.account

import android.view.ViewGroup
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.HumanVerification
import com.coderzoe.seekx.data.VerificationPage
import com.coderzoe.seekx.data.VerificationStatus
import com.coderzoe.seekx.ui.FloatingDialog
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.Spinner

private val WIDGET_WIDTH = 320.dp
private val WIDGET_HEIGHT = 90.dp
private val CARD_PADDING = 16.dp
private val CARD_MAX_WIDTH = WIDGET_WIDTH + CARD_PADDING * 2
private val CARD_SHAPE = RoundedCornerShape(24.dp)

/** app 最外层：正在跑的验证页都挂在界面里、不显示；等了一会儿还没通过的那一页盖在当前页面上让用户点 */
@Composable
fun VerificationHost(verification: HumanVerification) {
    val attached by verification.attached.collectAsStateWithLifecycle()
    val asking by verification.asking.collectAsStateWithLifecycle()
    var shown by remember { mutableStateOf<VerificationPage?>(null) }
    val next = asking.firstOrNull()
    LaunchedEffect(next, shown) { if (shown == null) shown = next }
    attached.forEach { page -> if (page !== shown) key(page) { KeptPage(page) } }
    shown?.let { page ->
        key(page) { VerificationDialog(page, asked = page in asking, onCancel = { verification.cancel(page) }, onClosed = { shown = null }) }
    }
}

/** 挂在界面里、不显示的验证页，按验证框的大小排，验证照常进行 */
@Composable
private fun KeptPage(page: VerificationPage) {
    PageView(page, Modifier.offstage().size(WIDGET_WIDTH, WIDGET_HEIGHT))
}

/**
 * 盖在页面上的验证卡片：asked 变成 false（通过了）时收起；点取消、点外面、按返回都是取消。
 * Cloudflare 的整页验证撑到屏幕能用的高度，网页放不下时在里面上下滑；只有验证框时按内容的高度
 */
@Composable
private fun VerificationDialog(page: VerificationPage, asked: Boolean, onCancel: () -> Unit, onClosed: () -> Unit) {
    val status by page.status.collectAsStateWithLifecycle()
    val fullPage = status == VerificationStatus.FullPage
    val cancel = {
        onCancel()
        onClosed()
    }
    FloatingDialog(onDismiss = cancel) { modal ->
        LaunchedEffect(asked) { if (!asked) modal.dismiss(onClosed) }
        Surface(shape = CARD_SHAPE, modifier = Modifier.padding(CARD_PADDING).widthIn(max = CARD_MAX_WIDTH).then(if (fullPage) Modifier.fillMaxHeight() else Modifier)) {
            Column(Modifier.padding(CARD_PADDING), horizontalAlignment = Alignment.CenterHorizontally) {
                if (fullPage) {
                    Heading()
                    PageView(page, Modifier.fillMaxWidth().weight(1f))
                } else {
                    Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                        Heading()
                        PageView(page, Modifier.fillMaxWidth().height(WIDGET_HEIGHT))
                    }
                }
                PlainTextButton("取消", { modal.dismiss(cancel) })
            }
        }
    }
}

/** 卡片上面的标题和说明 */
@Composable
private fun Heading() {
    Text("人机验证", style = MaterialTheme.typography.titleMedium)
    Spacer(Modifier.height(4.dp))
    Text("如果出现勾选框，请点击完成", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Spacer(Modifier.height(12.dp))
}

/** 验证页的网页，大小由放它的地方定；还没出验证框时转圈 */
@Composable
private fun PageView(page: VerificationPage, modifier: Modifier) {
    val status by page.status.collectAsStateWithLifecycle()
    val pageShown = status == VerificationStatus.Widget || status == VerificationStatus.FullPage
    Box(modifier.widthIn(max = WIDGET_WIDTH), contentAlignment = Alignment.Center) {
        AndroidView(
            factory = { page.view.apply { (parent as? ViewGroup)?.removeView(this) } },
            modifier = Modifier.fillMaxSize().alpha(if (pageShown) 1f else 0f),
        )
        if (!pageShown) Spinner()
    }
}

/** 按实际大小测量和绘制，但不占位置、不可见 */
private fun Modifier.offstage() = alpha(0f).layout { measurable, _ ->
    val placeable = measurable.measure(Constraints())
    layout(0, 0) { placeable.place(0, 0) }
}
