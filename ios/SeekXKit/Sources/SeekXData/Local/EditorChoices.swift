import Foundation
import Observation

private let chatMarkdownKey = "editor.chat-markdown"

/// 编辑器记住的选择，按账号记在本机：私信按不按 Markdown 发。没登录时用默认值，改了也不记
@Observable
public final class EditorChoices {
    /// 私信按 Markdown 发，默认关，和网页一样记住上次的选择
    public private(set) var chatMarkdown: Bool

    @ObservationIgnored private let sessionStore: SessionStore
    @ObservationIgnored private let defaults = UserDefaults.standard

    init(sessionStore: SessionStore) {
        self.sessionStore = sessionStore
        chatMarkdown = false
        load(sessionStore.identity)
        sessionStore.followIdentity { [weak self] who in self?.load(who) }
    }

    public func toggleChatMarkdown() {
        chatMarkdown.toggle()
        if let uid = sessionStore.identity.uid { defaults.set(chatMarkdown, forKey: AccountDefaults.key(chatMarkdownKey, uid)) }
    }

    private func load(_ who: Identity) {
        chatMarkdown = who.uid.flatMap { defaults.object(forKey: AccountDefaults.key(chatMarkdownKey, $0)) as? Bool } ?? false
    }
}
