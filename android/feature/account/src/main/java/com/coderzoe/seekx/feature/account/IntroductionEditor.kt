package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.coderzoe.seekx.core.Introduction
import com.coderzoe.seekx.core.NodeSeek
import com.coderzoe.seekx.data.MyProfile
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.editor.EditorKind
import com.coderzoe.seekx.editor.EditorSession
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.ToastState
import com.coderzoe.seekx.ui.Work
import kotlinx.coroutines.CoroutineScope

/** 编辑资料里能改的三项，和网页设置页"个人信息"的三个框一一对应：标题、网页框里的提示字（没打字时显示在框里，Readme 的在它的编辑器里）、从资料里读和改回资料里 */
internal enum class IntroductionField(val title: String, val placeholder: String?) {
    Bio("Bio", "请用一句话介绍自己"),
    Signature("签名", "帖子内容下显示；支持markdown；不支持图片和引用"),
    Readme("Readme", null);

    fun read(introduction: Introduction): String = when (this) {
        Bio -> introduction.bio
        Signature -> introduction.signature
        Readme -> introduction.readme
    }

    fun write(introduction: Introduction, text: String): Introduction = when (this) {
        Bio -> introduction.copy(bio = text)
        Signature -> introduction.copy(signature = text)
        Readme -> introduction.copy(readme = text)
    }
}

/** 改 Bio、签名和 Readme：取到的三项、正在改的那一项和它的文字；保存时只换掉这一项，另两项用站点上现在的，存好后交给 onToast 网页的原话 */
internal class IntroductionEditor(private val myProfile: MyProfile, scope: CoroutineScope, actionScope: CoroutineScope, private val onToast: (Toast) -> Unit) {
    /** 取到的三项，还没取到时为 null */
    var loaded by mutableStateOf<Introduction?>(null)
        private set

    /** 取不到时给用户看的原因 */
    var failure by mutableStateOf<String?>(null)
        private set

    /** 正在改的那一项，没在改时为 null */
    var editing by mutableStateOf<IntroductionField?>(null)
        private set

    /** 正在改的那一项的文字 */
    val text = TextFieldState()

    /** Readme 的整页编辑器编辑的就是 [text] */
    val readmeSession = EditorSession(IntroductionField.Readme.title, text, postId = null, kind = EditorKind.Readme)

    /** 改某一项的那一层里的提示 */
    val toasts = ToastState()

    private val loading = Work(scope, Throwable::userMessage) { failure = it }
    private val sending = Work(actionScope, Throwable::userMessage) { toasts.show(Toast.failed(it)) }

    val submitting: Boolean get() = sending.running

    init {
        load()
    }

    fun load() {
        failure = null
        loading.restart { loaded = myProfile.load() }
    }

    fun open(field: IntroductionField) {
        val current = loaded ?: return
        text.setTextAndPlaceCursorAtEnd(field.read(current))
        editing = field
    }

    fun close() {
        editing = null
    }

    fun save() {
        val field = editing ?: return
        val typed = text.text.toString()
        sending.start {
            loaded = myProfile.save { field.write(it, typed) }
            if (editing == field) editing = null
            onToast(Toast.done(NodeSeek.INTRODUCTION_SAVED))
        }
    }
}
