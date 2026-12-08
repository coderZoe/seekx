import Foundation
import Observation

private let chatMarkdownKey = "chat-markdown"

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
        if let key = Self.key(chatMarkdownKey, sessionStore.identity) { defaults.set(chatMarkdown, forKey: key) }
    }

    private func load(_ who: Identity) {
        chatMarkdown = Self.key(chatMarkdownKey, who).flatMap { defaults.object(forKey: $0) as? Bool } ?? false
    }

    /// 这个账号的这个选择存在哪个键下，没登录时为 nil
    private static func key(_ name: String, _ who: Identity) -> String? {
        who.uid.map { "editor.\(name).account-\($0)" }
    }
}
