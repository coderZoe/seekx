import Foundation
import SeekXCore

private let draftsFile = "drafts.json"
private let newPostFile = "new-post-draft.json"
private let newPostKey = "new-post"

/// 草稿是写给哪儿的：发新帖只有一份；回复按帖子一份，回复的是谁写在草稿里的回复标记里；编辑按那一层（评论 id）一份
public enum DraftTarget: Hashable, Sendable {
    case newPost
    case reply(postId: Int)
    case edit(commentId: Int)
}

/// 编辑框里的字：title 只有发帖和编辑主楼有
public struct Draft: Hashable, Sendable {
    public let title: String?
    public let content: String

    public init(title: String?, content: String) {
        self.title = title
        self.content = content
    }
}

/// 存在本机的一份草稿，original 是编辑草稿开始写时那一层的原文
nonisolated struct SavedDraft: Codable, Sendable {
    let key: String
    let title: String?
    let content: String
    let originalTitle: String?
    let originalContent: String?
}

/// 存在本机的格式（规矩见 `LocalData`）
nonisolated extension SavedDraft {
    private enum CodingKeys: String, CodingKey {
        case key = "key", title = "title", content = "content", originalTitle = "originalTitle", originalContent = "originalContent"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        content = try c.decode(String.self, forKey: .content)
        originalTitle = try c.decodeIfPresent(String.self, forKey: .originalTitle)
        originalContent = try c.decodeIfPresent(String.self, forKey: .originalContent)
    }
}

/// 没发出去的草稿：发帖一份，回复按帖子、编辑按那一层各一份，每个账号合计最多 `maxDrafts` 份，超了删最久没改过的；按账号存在本机，
/// 正文删空、编辑改回原文时删掉，编辑的那一层在别处改过时作废，清空缓存时一起删；设置里关掉时照样存，只是不拿出来
public final class Drafts {
    private let newPost: IdentityRecords<String, SavedDraft>
    private let others: IdentityRecords<String, SavedDraft>
    private let settings: Settings

    init(sessionStore: SessionStore, settings: Settings) {
        newPost = IdentityRecords(sessionStore: sessionStore, fileName: newPostFile, limit: 1, key: \.key)
        others = IdentityRecords(sessionStore: sessionStore, fileName: draftsFile, limit: maxDrafts, key: \.key)
        self.settings = settings
    }

    /// 打开编辑框时拿出来接着写的草稿，没有或设置里关掉了时为 nil；original 是那一层现在的原文，和草稿开始写时的不一样时删掉这份草稿
    public func offered(_ target: DraftTarget, original: Draft? = nil) -> Draft? {
        guard settings.offerDrafts, let saved = records(target).records[key(target)] else { return nil }
        if let original, saved.originalTitle != original.title || saved.originalContent != original.content {
            remove(target)
            return nil
        }
        return Draft(title: saved.title, content: saved.content)
    }

    /// 存下编辑框里现在的字，最近存的排最前面。正文是空的，或者编辑时和原文 original 一样，就删掉这份
    public func save(_ target: DraftTarget, _ draft: Draft, original: Draft? = nil) {
        if draft.content.isEmpty || draft == original { return remove(target) }
        let key = key(target)
        records(target).put(key) { _ in
            SavedDraft(key: key, title: draft.title, content: draft.content, originalTitle: original?.title, originalContent: original?.content)
        }
    }

    public func remove(_ target: DraftTarget) {
        records(target).remove([key(target)])
    }

    /// 所有账号的草稿一共占多少字节
    func storedBytes() -> Int {
        newPost.storedBytes() + others.storedBytes()
    }

    /// 删掉所有账号的草稿
    func clearAll() {
        newPost.clearAll()
        others.clearAll()
    }

    private func records(_ target: DraftTarget) -> IdentityRecords<String, SavedDraft> {
        target == .newPost ? newPost : others
    }

    private func key(_ target: DraftTarget) -> String {
        switch target {
        case .newPost: newPostKey
        case .reply(let postId): "reply-\(postId)"
        case .edit(let commentId): "edit-\(commentId)"
        }
    }
}
