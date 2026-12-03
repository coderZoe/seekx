package com.coderzoe.seekx.editor

import com.coderzoe.seekx.data.EditorChoices
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.Payments
import kotlinx.coroutines.CoroutineScope

/** 编辑面板用到的工具：上传图片、插入投票和收款码，和按账号记住的编辑器选择；scope 要比编辑面板活得久，关掉面板后没做完的照样做完 */
class EditorTools(forum: Forum, scope: CoroutineScope) {
    internal val uploads = ImageUploads(forum.images, scope)
    internal val voteMaker = VoteMaker(forum.votes, scope)
    internal val payments: Payments = forum.payments
    internal val choices: EditorChoices = forum.editorChoices
}
