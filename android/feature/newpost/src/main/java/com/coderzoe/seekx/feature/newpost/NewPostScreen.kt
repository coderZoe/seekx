package com.coderzoe.seekx.feature.newpost

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.editor.EditorPage
import com.coderzoe.seekx.editor.FeeAlert
import com.coderzoe.seekx.editor.PostTitleField
import com.coderzoe.seekx.editor.StartFocus
import com.coderzoe.seekx.ui.PostTarget

/** 发帖页：标题、正文，工具栏上方两枚胶囊选板块和阅读限制；category 是先选好的板块，发出去后用 onPublished 打开新帖，认不出新帖 id 时只关掉 */
@Composable
fun NewPostScreen(forum: Forum, category: String?, onClose: () -> Unit, onPublished: (PostTarget) -> Unit) {
    val vm: NewPostViewModel = viewModel { NewPostViewModel(forum, category) }
    val categories by vm.categories.collectAsStateWithLifecycle()
    val readLimits by vm.readLimits.collectAsStateWithLifecycle()
    var picking by rememberSaveable { mutableStateOf(false) }
    var closing by remember { mutableStateOf(false) }

    EditorPage(
        session = vm.session,
        open = !closing && vm.published == null,
        tools = vm.tools,
        submitting = vm.submitting,
        onSubmit = vm::submit,
        onClose = {
            closing = true
            onClose()
        },
        toasts = vm.toasts,
        header = { PostTitleField(vm.title, it) },
        accessory = {
            PostOptions(
                category = vm.category(categories),
                readLimit = vm.readLimit,
                readLimits = readLimits,
                onPickCategory = {
                    vm.prepare()
                    picking = true
                },
                onReadLimit = { vm.readLimit = it },
            )
        },
        startFocus = StartFocus.Title,
    )

    if (picking) {
        CategoryPanel(categories, vm.categoryKey, onPick = { vm.categoryKey = it.key }, onDismiss = { picking = false })
    }
    FeeAlert(vm.fee)

    val published = vm.published
    LaunchedEffect(published) {
        if (published == null) return@LaunchedEffect
        val postId = published.postId
        if (postId != null) onPublished(PostTarget(postId, published.title, commentCount = 0)) else onClose()
    }
}
