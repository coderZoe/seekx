package com.coderzoe.seekx.data

import kotlinx.coroutines.flow.StateFlow

private const val FORMATTING_KEY = "editor-formatting"
private const val EXPANDED_KEY = "editor-toolbar-expanded"
private const val STICKER_GROUP_KEY = "editor-sticker-group"
private const val CHAT_MARKDOWN_KEY = "chat_markdown"

/** 编辑器记住的选择，按账号记：编辑面板显示不显示格式按钮、工具栏展开没有、表情面板停在哪一组、私信按不按 Markdown 发 */
class EditorChoices internal constructor(storage: AccountStorage) {
    private val formatting = storage.flag(FORMATTING_KEY, default = true)
    private val expanded = storage.flag(EXPANDED_KEY, default = false)
    private val group = storage.text(STICKER_GROUP_KEY)
    private val markdown = storage.flag(CHAT_MARKDOWN_KEY, default = false)

    /** 编辑面板显示格式按钮 */
    val formattingShown: StateFlow<Boolean> = formatting.state

    /** 工具栏展开了其余的行 */
    val toolbarExpanded: StateFlow<Boolean> = expanded.state

    /** 表情面板上次切到的那一组的组名，还没切过时为 null */
    val stickerGroup: StateFlow<String?> = group.state

    /** 私信按 Markdown 发，默认关，和网页一样记住上次的选择 */
    val chatMarkdown: StateFlow<Boolean> = markdown.state

    fun toggleFormatting() = formatting.set(!formatting.state.value)

    fun toggleToolbar() = expanded.set(!expanded.state.value)

    fun chooseStickerGroup(name: String) = group.set(name)

    fun toggleChatMarkdown() = markdown.set(!markdown.state.value)
}
