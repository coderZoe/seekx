import Foundation
import SeekXCore
import SeekXData

/// 编辑框的草稿：先把上次没发出去的（没有时是编辑的原文 original）填进还空着的 title 和 text，之后随写随存，停下输入 `draftSaveDelay` 后存一次
@MainActor
public final class DraftKeeper {
    private let drafts: Drafts
    private let target: DraftTarget
    private let title: EditorBuffer?
    private let text: EditorBuffer
    private let original: Draft?
    private var done = false
    private var pending: Task<Void, Never>?

    public init(drafts: Drafts, target: DraftTarget, title: EditorBuffer?, text: EditorBuffer, original: Draft?) {
        self.drafts = drafts
        self.target = target
        self.title = title
        self.text = text
        self.original = original
        fill(drafts.offered(target, original: original) ?? original)
        let changed: () -> Void = { [weak self] in self?.scheduleSave() }
        title?.onChange = changed
        text.onChange = changed
    }

    /// 马上存，不等停下输入
    public func flush() {
        pending?.cancel()
        save()
    }

    /// 关掉了、没发出去：马上存，之后不再存
    public func close() {
        flush()
        stop()
    }

    /// 发出去了：删掉草稿，之后不再存
    public func sent() {
        stop()
        drafts.remove(target)
    }

    private func stop() {
        done = true
        pending?.cancel()
        title?.onChange = nil
        text.onChange = nil
    }

    private func fill(_ draft: Draft?) {
        guard let draft, text.text.isEmpty, title?.text.isEmpty ?? true else { return }
        title?.setText(draft.title ?? "")
        text.setText(draft.content)
    }

    private func scheduleSave() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: draftSaveDelay)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func save() {
        guard !done else { return }
        drafts.save(target, Draft(title: title?.text, content: text.text), original: original)
    }
}

/// 回复一个帖子的草稿：每个帖子一份，接着上次没发出去的写；回复、引用某一层时在后面接上站点按钮写入的标记
@MainActor
public final class ReplyDraft {
    public let postId: Int
    public let text = EditorBuffer()
    private let keeper: DraftKeeper

    public init(drafts: Drafts, postId: Int) {
        self.postId = postId
        keeper = DraftKeeper(drafts: drafts, target: .reply(postId: postId), title: nil, text: text, original: nil)
    }

    /// 接上回复 floor 层的标记
    public func reply(floor: Int, name: String) {
        text.setText(NodeSeek.withReply(text.text, postId: postId, floor: floor, name: name))
    }

    /// 接上这一层的引用
    public func quote(_ comment: Comment) {
        text.setText(NodeSeek.withQuote(text.text, postId: postId, comment: comment))
    }

    /// 马上存
    public func flush() {
        keeper.flush()
    }

    /// published 发出去了：从草稿里去掉，等站点回话时接着写的留下，之后接着能回复
    public func sent(_ published: String) {
        text.setText(String(text.text.trimmingPrefix(published).trimmingPrefix(while: \.isWhitespace)))
        keeper.flush()
    }
}
