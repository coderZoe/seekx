package com.coderzoe.seekx.editor

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.sheetSurface

/** 盖满整屏的编辑页：和编辑面板一样但没有半屏、不能拖；header 是正文上面的标题，accessory 是工具栏上方的选项，open 为 false 时收起键盘 */
@Composable
fun EditorPage(
    session: EditorSession,
    open: Boolean,
    tools: EditorTools,
    submitting: Boolean,
    onSubmit: () -> Unit,
    onClose: () -> Unit,
    toasts: ToastState,
    header: @Composable (titleFocus: FocusRequester) -> Unit,
    accessory: @Composable () -> Unit,
    startFocus: StartFocus,
) {
    EditorFrame(session, open, tools) { keyboardArea, focus, onInsert ->
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.sheetSurface) {
            Box(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top))) {
                EditorPanel(
                    session = session,
                    uploads = tools.uploads,
                    choices = tools.choices,
                    keyboardArea = keyboardArea,
                    focus = focus,
                    modifier = Modifier.fillMaxSize(),
                    handle = null,
                    toolbarLift = { keyboardArea.coveredNow(this) },
                    canSubmit = { true },
                    submitting = submitting,
                    onSubmit = onSubmit,
                    onClose = onClose,
                    onInsert = onInsert,
                    toasts = toasts,
                    header = header,
                    accessory = accessory,
                    startFocus = startFocus,
                )
            }
        }
    }
}
