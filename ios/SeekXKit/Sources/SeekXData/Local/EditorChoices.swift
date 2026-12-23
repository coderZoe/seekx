import Combine
import Foundation

private let formattingKey = "editor.formatting"
private let expandedKey = "editor.toolbar-expanded"
private let stickerGroupKey = "editor.sticker-group"
private let chatMarkdownKey = "editor.chat-markdown"

/// 编辑器记住的选择，按账号记在本机：编辑面板显示不显示格式按钮、工具栏展开没有、表情面板停在哪一组、私信按不按 Markdown 发。
/// 没登录时用默认值，改了也不记
public final class EditorChoices: ObservableObject {
    /// 编辑面板显示格式按钮，默认显示
    @Published public private(set) var formattingShown = true

    /// 工具栏展开了其余的行，默认不展开
    @Published public private(set) var toolbarExpanded = false

    /// 表情面板上次切到的那一组的组名，还没切过时为 nil
    @Published public private(set) var stickerGroup: String?

    /// 私信按 Markdown 发，默认关，和网页一样记住上次的选择
    @Published public private(set) var chatMarkdown = false

    private let sessionStore: SessionStore
    private let defaults = UserDefaults.standard

    init(sessionStore: SessionStore) {
        self.sessionStore = sessionStore
        load(sessionStore.identity)
        sessionStore.followIdentity { [weak self] who in self?.load(who) }
    }

    public func toggleFormatting() {
        formattingShown.toggle()
        remember(formattingShown, formattingKey)
    }

    public func toggleToolbar() {
        toolbarExpanded.toggle()
        remember(toolbarExpanded, expandedKey)
    }

    public func chooseStickerGroup(_ name: String) {
        stickerGroup = name
        remember(name, stickerGroupKey)
    }

    public func toggleChatMarkdown() {
        chatMarkdown.toggle()
        remember(chatMarkdown, chatMarkdownKey)
    }

    /// 登录着时按账号记下来
    private func remember(_ value: Any, _ key: String) {
        if let uid = sessionStore.identity.uid { defaults.set(value, forKey: AccountDefaults.key(key, uid)) }
    }

    private func load(_ who: Identity) {
        func stored(_ key: String) -> Any? { who.uid.flatMap { defaults.object(forKey: AccountDefaults.key(key, $0)) } }
        formattingShown = stored(formattingKey) as? Bool ?? true
        toolbarExpanded = stored(expandedKey) as? Bool ?? false
        stickerGroup = stored(stickerGroupKey) as? String
        chatMarkdown = stored(chatMarkdownKey) as? Bool ?? false
    }
}
