package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier

/** 看图用的全屏窗口（[Modal]）：深色底铺满整个屏幕，内容居中，出现时淡入、收起时淡出；content 拿到的 close 是关掉它：先淡出再调 onDismiss */
@Composable
fun ViewerDialog(onDismiss: () -> Unit, content: @Composable BoxScope.(close: () -> Unit) -> Unit) {
    val dismiss by rememberUpdatedState(onDismiss)
    Modal(onDismiss) { modal ->
        val close = { modal.dismiss { dismiss() } }
        modal.Animated {
            Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.viewerBackdrop), contentAlignment = Alignment.Center) { content(close) }
        }
    }
}
